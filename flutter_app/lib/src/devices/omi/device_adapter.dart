import 'dart:async';
import 'dart:typed_data';

import '../audio_codec_decoder.dart';
import '../audio_device_adapter.dart';
import '../ble/gatt_connector_transport.dart';
import '../ble/gatt_transport.dart';
import '../dongle/dongle_connector.dart';
import '../../diagnostics/client_diagnostic_log.dart';
import 'base_connector.dart';
import 'device_factory.dart';
import 'device_models.dart';
import 'offline_sync.dart';

/// Shared GATT adapter for every capture-capable wearable protocol (Omi,
/// OmiGlass, HeyPocket, Memoket, …).
///
/// There is deliberately one scanner and connection owner for the complete
/// family. This avoids competing browser choosers/native scans while keeping
/// every device's wire protocol in its own connector.
class DeviceAdapter
    implements
        AudioDeviceAdapter,
        StorageSyncCapableAdapter,
        RadioLinkCapableAdapter {
  DeviceAdapter({GattTransport? gatt}) : _gatt = gatt ?? createGattTransport();

  /// Primary services used to select supported wearables during the scan.
  static const List<String> _serviceUuids = <String>[
    WearableDeviceUuids.omiService,
    WearableDeviceUuids.heyPocketService,
    WearableDeviceUuids.memoketService,
  ];

  /// Secondary services the connectors access once connected. They never select
  /// a device, but on web they must still be granted at chooser time — without
  /// them Omi's offline sync (storage) and the battery/button/time-sync reads
  /// fail with a SecurityError in the browser and nowhere else.
  static const List<String> _secondaryServiceUuids = <String>[
    WearableDeviceUuids.omiStorageService,
    WearableDeviceUuids.neorecallDongleService,
    WearableDeviceUuids.batteryService,
    WearableDeviceUuids.buttonService,
    WearableDeviceUuids.timeSyncService,
  ];

  final GattTransport _gatt;
  final StreamController<AudioDeviceDescriptor> _discoveries =
      StreamController<AudioDeviceDescriptor>.broadcast();
  final StreamController<DeviceControlEvent> _controlEvents =
      StreamController<DeviceControlEvent>.broadcast();
  final StreamController<Uint8List> _pcm =
      StreamController<Uint8List>.broadcast();
  final StreamController<DeviceTransportState> _states =
      StreamController<DeviceTransportState>.broadcast();
  final Map<String, DiscoveredWearable> _found = <String, DiscoveredWearable>{};

  static const Duration _linkWatchdogInterval = Duration(seconds: 8);

  StreamSubscription<GattPeripheral>? _scanSub;
  StreamSubscription<bool>? _connectionSub;
  StreamSubscription<GattAvailability>? _availabilitySub;
  StreamSubscription<List<int>>? _audioSub;
  StreamSubscription<List<int>>? _buttonSub;
  StreamSubscription<int>? _batterySub;
  Timer? _linkWatchdog;
  Timer? _batteryPoll;
  static const Duration _batteryPollInterval = Duration(seconds: 30);
  WearableConnector? _connector;

  /// The connected device's offline-storage capability, if it exposes one.
  @override
  WearableOfflineSync? get offlineSyncConnector {
    final connector = _connector;
    return connector is WearableOfflineSync
        ? connector as WearableOfflineSync
        : null;
  }

  /// Control & BLE OTA surface when connected to a NeoRecall Dongle.
  DongleControlController? get activeDongle {
    final connector = _connector;
    return connector is DongleConnector ? connector.control : null;
  }

  WearableAudioDecoder? _decoder;
  WearableAudioDecoder? _frameDecoder;
  OmiFrameAssembler? _assembler;
  DeviceTransportState _state = DeviceTransportState.disconnected;
  bool _initialized = false;
  bool _disposed = false;

  /// Current transport state. Broadcast [transportStates] can miss the value
  /// already in force when a subscriber attaches.
  DeviceTransportState get currentState => _state;
  bool _resumeRecordingAfterReconnect = false;
  bool _intentionalDisconnect = false;

  @override
  String get id => 'omi_family';
  @override
  String get displayName => 'Bluetooth audio devices';
  @override
  String get transport => 'bluetooth_le';
  @override
  Stream<AudioDeviceDescriptor> get discoveries => _discoveries.stream;
  @override
  Stream<DeviceControlEvent> get controlEvents => _controlEvents.stream;
  @override
  Stream<Uint8List> get pcm16Stream => _pcm.stream;
  @override
  Stream<DeviceTransportState> get transportStates => _states.stream;

  @override
  Stream<bool> get radioReadyChanges =>
      _gatt.availabilityChanges.map(_radioCanConnect).distinct();

  @override
  Future<bool> radioIsReady() async {
    final availability = await _gatt.availability();
    return _radioCanConnect(availability);
  }

  @override
  Future<bool> hasLiveLink() async {
    if (_connector == null) return false;
    if (_state != DeviceTransportState.connectedStandby &&
        _state != DeviceTransportState.recording) {
      return false;
    }
    if (!await radioIsReady()) return false;
    try {
      return await _gatt.isDeviceConnected(_connector!.device.id);
    } catch (_) {
      return false;
    }
  }

  static bool _radioCanConnect(GattAvailability value) =>
      value == GattAvailability.ready || value == GattAvailability.unknown;

  bool get _hasLinkState =>
      _state == DeviceTransportState.connecting ||
      _state == DeviceTransportState.connectedStandby ||
      _state == DeviceTransportState.recording;

  void _setState(DeviceTransportState next) {
    if (_state == next) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    if (_disposed) throw StateError('DeviceAdapter is already disposed.');
    final availability = await _gatt.availability();
    if (availability == GattAvailability.unsupported) {
      throw UnsupportedError('Bluetooth LE is unavailable on this platform.');
    }
    _availabilitySub ??= _gatt.availabilityChanges.listen(_handleRadioChange);
    _initialized = true;
  }

  void _handleRadioChange(GattAvailability value) {
    if (_radioCanConnect(value) || !_hasLinkState) return;
    ClientDiagnosticLog.instance.record(
      'bluetooth',
      'radio_unavailable',
      details: <String, Object?>{'availability': value.name},
    );
    unawaited(_disconnectProtocol(clearResumeIntent: false));
  }

  Future<void> _ensureRadioReady() async {
    final availability = await _gatt.availability();
    if (availability == GattAvailability.poweredOff) {
      throw StateError('Bluetooth is turned off.');
    }
    if (availability == GattAvailability.unauthorized) {
      throw StateError('Bluetooth permission was not granted.');
    }
    if (availability == GattAvailability.unsupported) {
      throw UnsupportedError('Bluetooth LE is unavailable on this platform.');
    }
  }

  void _startLinkWatchdog() {
    _linkWatchdog?.cancel();
    _linkWatchdog = Timer.periodic(_linkWatchdogInterval, (_) {
      unawaited(_verifyLiveLink());
    });
  }

  void _stopLinkWatchdog() {
    _linkWatchdog?.cancel();
    _linkWatchdog = null;
  }

  Future<void> _verifyLiveLink() async {
    if (_state != DeviceTransportState.connectedStandby &&
        _state != DeviceTransportState.recording) {
      return;
    }
    if (!await radioIsReady()) {
      await _disconnectProtocol(clearResumeIntent: false);
      return;
    }
    final connector = _connector;
    if (connector == null) return;
    final live = await _gatt.isDeviceConnected(connector.device.id);
    if (live) return;
    if (_state != DeviceTransportState.connectedStandby &&
        _state != DeviceTransportState.recording) {
      return;
    }
    ClientDiagnosticLog.instance.record(
      'bluetooth',
      'stale_link',
      level: 'warning',
      details: <String, Object?>{'name': connector.device.name},
    );
    if (_state == DeviceTransportState.recording) {
      _resumeRecordingAfterReconnect = true;
    }
    await _disconnectProtocol(clearResumeIntent: false);
  }

  @override
  Future<void> startScan({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    await initialize();
    await _gatt.requestAccess();
    await _ensureRadioReady();
    await stopScan();
    _found.clear();
    _scanSub = _gatt.discoveries.listen(
      _handlePeripheral,
      onError: _discoveries.addError,
    );
    await _gatt.startScan(
      const GattScanSpec(
        serviceUuids: _serviceUuids,
        optionalServiceUuids: _secondaryServiceUuids,
        namePrefixes: <String>[
          ...DiscoveredWearable.heyPocketNamePrefixes,
          ...DiscoveredWearable.memoketNamePrefixes,
          // Omi/OmiGlass advertise their 128-bit service, but include the name
          // prefixes too so discovery still works on platforms/firmware that do
          // not put the service UUID in the advertisement (scan filters are OR).
          'Omi',
          'OmiGlass',
          'OpenGlass',
        ],
      ),
      timeout: timeout,
    );
  }

  void _handlePeripheral(GattPeripheral peripheral) {
    final advertised = peripheral.name.trim();
    final services = peripheral.serviceUuids
        .map((value) => value.toLowerCase())
        .toList(growable: false);
    final type = DiscoveredWearable.classify(
      name: advertised,
      serviceUuids: services,
    );
    if (type == WearableDeviceType.custom && advertised.isEmpty) return;
    final name = advertised.isEmpty
        ? DiscoveredWearable.protocolLabel(type)
        : advertised;
    final wearable = DiscoveredWearable(
      id: peripheral.id,
      name: name,
      type: type,
      rssi: peripheral.rssi ?? 0,
      serviceUuids: services,
    );
    final old = _found[wearable.id];
    if (old != null && old.rssi == wearable.rssi) return;
    final identityValidated = _hasValidatedIdentity(wearable);
    final locallyDecodable = _hasLocalDecoder(type);
    ClientDiagnosticLog.instance.record(
      'bluetooth',
      'peripheral_discovered',
      details: <String, Object?>{
        'name': name,
        'classifiedType': type.name,
        'advertisedServices': services,
        'identityValidated': identityValidated,
        'locallyDecodable': locallyDecodable,
      },
    );
    // Never list arbitrary nearby BLE peripherals. Compatibility probing used
    // to happen only after a user tapped one of those rows, which filled the UI
    // with unrelated watches, TVs, and accessories while the real PK01 name was
    // missed. A supported device must identify itself by its protocol service
    // or one of the protocol's advertised names before it reaches the UI.
    if (!identityValidated || !locallyDecodable) {
      return;
    }
    _found[wearable.id] = wearable;
    if (!_discoveries.isClosed) _discoveries.add(_toDescriptor(wearable));
  }

  bool _hasValidatedIdentity(DiscoveredWearable device) {
    bool has(String uuid) => device.serviceUuids.contains(uuid.toLowerCase());
    final name = device.name.toLowerCase();
    return switch (device.type) {
      WearableDeviceType.omi =>
        has(WearableDeviceUuids.omiService) || name.startsWith('omi'),
      // Same OR shape as every other device: the scan deliberately carries the
      // 'OmiGlass'/'OpenGlass' name prefixes for firmware that does not put the
      // service UUID in its advertisement, so requiring BOTH would reject the
      // very devices those prefixes exist to find. Only those two prefixes
      // classify as omiGlass, so the name alone is already specific.
      WearableDeviceType.omiGlass =>
        has(WearableDeviceUuids.omiService) ||
            name.startsWith('omiglass') ||
            name.startsWith('openglass'),
      WearableDeviceType.heyPocket =>
        has(WearableDeviceUuids.heyPocketService) ||
            DiscoveredWearable.hasHeyPocketName(device.name),
      WearableDeviceType.memoket =>
        has(WearableDeviceUuids.memoketService) ||
            DiscoveredWearable.hasMemoketName(device.name),
      WearableDeviceType.neorecallDongle =>
        has(WearableDeviceUuids.neorecallDongleService) ||
            has(WearableDeviceUuids.omiService) ||
            DiscoveredWearable.hasDongleName(device.name),
      WearableDeviceType.custom => false,
    };
  }

  bool _hasLocalDecoder(WearableDeviceType type) {
    return switch (type) {
      WearableDeviceType.omi ||
      WearableDeviceType.omiGlass ||
      WearableDeviceType.heyPocket ||
      WearableDeviceType.memoket ||
      WearableDeviceType.neorecallDongle => true,
      WearableDeviceType.custom => false,
    };
  }

  AudioDeviceDescriptor _toDescriptor(DiscoveredWearable device) {
    return AudioDeviceDescriptor(
      adapterId: id,
      deviceKey: device.id,
      displayName: device.name,
      transport: transport,
      supportsHardwareButtons:
          device.type == WearableDeviceType.omi ||
          device.type == WearableDeviceType.omiGlass ||
          device.type == WearableDeviceType.memoket,
      supportsMicrophone: device.type != WearableDeviceType.custom,
      metadata: <String, Object?>{
        'type': device.type.name,
        'rssi': device.rssi,
        'serviceUuids': device.serviceUuids,
        'compatibilityUnknown': device.type == WearableDeviceType.custom,
      },
    );
  }

  @override
  Future<void> stopScan() async {
    await _scanSub?.cancel();
    _scanSub = null;
    await _gatt.stopScan();
  }

  @override
  Future<void> connect(AudioDeviceDescriptor device) async {
    await initialize();
    await _ensureRadioReady();
    if (device.adapterId != id) {
      throw ArgumentError.value(device.adapterId, 'device.adapterId');
    }
    await stopScan();
    final resumeRecording = _resumeRecordingAfterReconnect;
    await _disconnectProtocol(clearResumeIntent: false);
    var wearable = _found[device.deviceKey] ?? _restoreDescriptor(device);
    if (wearable.type == WearableDeviceType.custom) {
      wearable = await _probeProtocol(wearable);
    }
    if (!_hasValidatedIdentity(wearable) || !_hasLocalDecoder(wearable.type)) {
      throw UnsupportedError(
        '${wearable.name} has no fully local, validated capture pipeline.',
      );
    }

    ClientDiagnosticLog.instance.record(
      'bluetooth',
      'connection_started',
      details: <String, Object?>{
        'name': wearable.name,
        'type': wearable.type.name,
      },
    );
    _setState(DeviceTransportState.connecting);
    final wearableTransport = GattConnectorTransport(
      gatt: _gatt,
      deviceId: wearable.id,
    );
    final connector = createWearableConnector(wearable, wearableTransport);
    _connectionSub = wearableTransport.connectionStateStream.listen((
      connected,
    ) {
      if (!connected &&
          !_intentionalDisconnect &&
          _state != DeviceTransportState.connecting) {
        if (_state == DeviceTransportState.recording) {
          _resumeRecordingAfterReconnect = true;
        }
        _setState(DeviceTransportState.disconnected);
      }
    });

    try {
      // Every supported wearable streams and syncs over a plain link; this is
      // verified against the real devices. Bonding is only requested on the
      // unknown-device probe path, where an encrypted characteristic may be the
      // thing being probed.
      // Battery and button notifies fire during the handshake. A broadcast
      // listener attached afterwards never sees that first reading, so the
      // record sheet stayed on "—" until the next (rare) change notify.
      _buttonSub = connector.buttonEvents.stream.listen(_handleButton);
      _batterySub = connector.batteryLevels.stream.listen(_handleBattery);
      await connector.connect(
        requiresPairing: false,
        resumeLive: resumeRecording,
      );
      _connector = connector;
      final omiFraming =
          wearable.type == WearableDeviceType.omi ||
          wearable.type == WearableDeviceType.omiGlass ||
          wearable.type == WearableDeviceType.neorecallDongle;
      _decoder = WearableAudioDecoder(
        codec: connector.codec,
        stripBleHeader: omiFraming,
      );
      _frameDecoder = WearableAudioDecoder(
        codec: connector.codec,
        stripBleHeader: false,
      );
      _assembler = omiFraming ? OmiFrameAssembler() : null;
      _audioSub = connector.audioBytes.stream.listen(_handleAudioPacket);
      _setState(DeviceTransportState.connectedStandby);
      _startLinkWatchdog();
      if (resumeRecording) {
        await connector.startRecording();
        _enterLiveLink();
      } else {
        await _refreshBattery();
        _startBatteryPoll();
      }
      ClientDiagnosticLog.instance.record(
        'bluetooth',
        'connection_ready',
        details: <String, Object?>{
          'name': wearable.name,
          'type': wearable.type.name,
          'codec': connector.codec.name,
          'resumeLive': resumeRecording,
        },
      );
    } catch (error) {
      ClientDiagnosticLog.instance.record(
        'bluetooth',
        'connection_failed',
        level: 'error',
        details: <String, Object?>{
          'name': wearable.name,
          'type': wearable.type.name,
          'error': error.toString(),
        },
      );
      try {
        await connector.dispose();
      } catch (_) {
        // Preserve the connection/setup error while still clearing local state.
      }
      await _clearProtocolState();
      _setState(DeviceTransportState.faulted);
      rethrow;
    }
  }

  Future<DiscoveredWearable> _probeProtocol(DiscoveredWearable device) async {
    var connected = false;
    try {
      await _gatt.connect(device.id, autoReconnect: false);
      connected = true;
      var services = await _gatt.discoverServices(device.id);
      var type = DiscoveredWearable.classify(
        name: device.name,
        serviceUuids: services,
      );
      var paired = false;
      if (type == WearableDeviceType.custom) {
        try {
          await _gatt.pair(device.id);
          paired = true;
          services = await _gatt.discoverServices(device.id);
          type = DiscoveredWearable.classify(
            name: device.name,
            serviceUuids: services,
          );
        } catch (error) {
          ClientDiagnosticLog.instance.record(
            'bluetooth',
            'pairing_failed',
            level: 'warning',
            details: <String, Object?>{
              'name': device.name,
              'error': error.toString(),
            },
          );
        }
      }
      final probed = DiscoveredWearable(
        id: device.id,
        name: device.name,
        type: type,
        rssi: device.rssi,
        serviceUuids: services,
      );
      ClientDiagnosticLog.instance.record(
        'bluetooth',
        'compatibility_checked',
        details: <String, Object?>{
          'name': device.name,
          'classifiedType': probed.type.name,
          'services': services,
          'paired': paired,
        },
      );
      return probed;
    } finally {
      if (connected) {
        try {
          await _gatt.disconnect(device.id);
        } catch (_) {}
      }
    }
  }

  DiscoveredWearable _restoreDescriptor(AudioDeviceDescriptor device) {
    final typeName = device.metadata['type'] as String?;
    final type = WearableDeviceType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => WearableDeviceType.custom,
    );
    return DiscoveredWearable(
      id: device.deviceKey,
      name: device.displayName,
      type: type,
      rssi: device.metadata['rssi'] as int? ?? 0,
      serviceUuids: List<String>.from(
        device.metadata['serviceUuids'] as List? ?? const <String>[],
      ),
    );
  }

  void _handleAudioPacket(List<int> packet) {
    final decoder = _decoder;
    if (decoder == null) return;
    final assembled = _assembler?.accept(packet);
    if (_assembler != null && assembled == null) return;
    final activeDecoder = assembled == null ? decoder : _frameDecoder!;
    final pcm = activeDecoder.decodePacket(assembled ?? packet);
    if (pcm != null && pcm.isNotEmpty && !_pcm.isClosed) {
      _pcm.add(pcm);
    } else if (activeDecoder.lastWarning != null) {
      _emitProtocolWarning(activeDecoder.lastWarning!);
    }
  }

  void _handleButton(List<int> value) {
    final code = value.isEmpty ? 0 : value.first;
    final type = switch (code) {
      1 => DeviceControlEventType.singlePress,
      2 => DeviceControlEventType.doublePress,
      3 => DeviceControlEventType.longPress,
      5 => DeviceControlEventType.buttonRelease,
      WearableControlCodes.startRecording =>
        DeviceControlEventType.startRecording,
      WearableControlCodes.stopRecording =>
        DeviceControlEventType.stopRecording,
      _ => DeviceControlEventType.custom,
    };
    if (!_controlEvents.isClosed) {
      _controlEvents.add(
        DeviceControlEvent(
          type: type,
          payload: <String, Object?>{'raw': value},
          receivedAt: DateTime.now().toUtc(),
        ),
      );
    }
  }

  Future<void> _refreshBattery() async {
    final connector = _connector;
    if (connector == null) return;
    // Vendor battery queries often share the control characteristic with
    // start/stop. A poll mid-take has halted live audio on Memoket and would
    // do the same on any protocol that multiplexes those writes.
    if (_state == DeviceTransportState.recording) return;
    try {
      final level = await connector.readBatteryLevel();
      if (level >= 0 && level <= 100) _handleBattery(level);
    } catch (_) {
      // A missed poll must not drop the last reading the UI is showing.
    }
  }

  void _startBatteryPoll() {
    _batteryPoll?.cancel();
    _batteryPoll = Timer.periodic(_batteryPollInterval, (_) {
      unawaited(_refreshBattery());
    });
  }

  void _handleBattery(int level) {
    if (!_controlEvents.isClosed) {
      _controlEvents.add(
        DeviceControlEvent(
          type: DeviceControlEventType.battery,
          payload: <String, Object?>{'level': level},
          receivedAt: DateTime.now().toUtc(),
        ),
      );
    }
  }

  void _emitProtocolWarning(String warning) {
    ClientDiagnosticLog.instance.record(
      'bluetooth_audio',
      'decode_warning',
      level: 'warning',
      details: <String, Object?>{'warning': warning},
    );
    if (!_controlEvents.isClosed) {
      _controlEvents.add(
        DeviceControlEvent(
          type: DeviceControlEventType.custom,
          payload: <String, Object?>{'warning': warning},
          receivedAt: DateTime.now().toUtc(),
        ),
      );
    }
  }

  @override
  Future<void> requestStartRecording() async {
    final connector = _connector;
    if (connector == null || _state != DeviceTransportState.connectedStandby) {
      throw StateError('No ready Bluetooth audio device is connected.');
    }
    final decoder = _decoder;
    if (decoder == null || !await decoder.ensureSupported()) {
      ClientDiagnosticLog.instance.record(
        'bluetooth_audio',
        'decoder_unavailable',
        level: 'error',
        details: <String, Object?>{
          'codec': connector.codec.name,
          'decoderStatus': wearableAudioCodecStatus,
        },
      );
      await disconnect();
      throw StateError(
        'The local audio decoder could not start. Restart NeoRecall and try again.',
      );
    }
    await connector.startRecording();
    _enterLiveLink();
  }

  /// Capture is running: keep the radio awake and do not poll vendor battery.
  /// Shared by an explicit start and by reconnect-while-recording.
  void _enterLiveLink() {
    _resumeRecordingAfterReconnect = true;
    _batteryPoll?.cancel();
    _batteryPoll = null;
    _setState(DeviceTransportState.recording);
  }

  @override
  Future<void> requestStopRecording() async {
    _resumeRecordingAfterReconnect = false;
    final connector = _connector;
    if (connector == null || _state != DeviceTransportState.recording) return;
    await connector.stopRecording();
    _setState(DeviceTransportState.connectedStandby);
    _startBatteryPoll();
  }

  @override
  Future<void> disconnect() async {
    await _disconnectProtocol(clearResumeIntent: true);
  }

  /// Drop the GATT session without forgetting that capture should resume.
  ///
  /// Radio loss and the hardware probe's mid-take drop both use this: the next
  /// [connect] rejoins live audio instead of treating the user as having
  /// stopped. Protocols that keep a take on flash (Memoket, HeyPocket) must
  /// not run a control handshake that would stop it.
  Future<void> disconnectPreservingCaptureIntent() async {
    if (_state == DeviceTransportState.recording) {
      _resumeRecordingAfterReconnect = true;
    }
    await _disconnectProtocol(clearResumeIntent: false);
  }

  Future<void> _disconnectProtocol({required bool clearResumeIntent}) async {
    if (clearResumeIntent) _resumeRecordingAfterReconnect = false;
    final connector = _connector;
    _connector = null;
    _intentionalDisconnect = true;
    try {
      if (connector != null) await connector.dispose();
    } finally {
      try {
        await _clearProtocolState();
        _setState(DeviceTransportState.disconnected);
      } finally {
        _intentionalDisconnect = false;
      }
    }
  }

  Future<void> _clearProtocolState() async {
    _stopLinkWatchdog();
    _batteryPoll?.cancel();
    _batteryPoll = null;
    await _cancelSafely(_audioSub);
    await _cancelSafely(_buttonSub);
    await _cancelSafely(_batterySub);
    await _cancelSafely(_connectionSub);
    _audioSub = null;
    _buttonSub = null;
    _batterySub = null;
    _connectionSub = null;
    _decoder?.dispose();
    _frameDecoder?.dispose();
    _decoder = null;
    _frameDecoder = null;
    _assembler?.reset();
    _assembler = null;
  }

  Future<void> _cancelSafely(StreamSubscription<dynamic>? subscription) async {
    try {
      await subscription?.cancel();
    } catch (_) {
      // Cleanup must continue after a transport/plugin failure.
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await stopScan();
    await disconnect();
    await _cancelSafely(_availabilitySub);
    _availabilitySub = null;
    _stopLinkWatchdog();
    await _gatt.dispose();
    _disposed = true;
    await _discoveries.close();
    await _controlEvents.close();
    await _pcm.close();
    await _states.close();
  }
}
