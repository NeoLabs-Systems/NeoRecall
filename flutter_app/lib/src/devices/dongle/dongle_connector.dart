import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../ble/gatt_connector_transport.dart';
import '../omi/omi_connector.dart';
import 'dongle_firmware_updater.dart';
import 'dongle_protocol.dart';

/// Controls the NeoRecall Dongle's Bluetooth Classic headphone bridge and
/// verified BLE OTA over the already-open wearable [WearableTransport].
///
/// Audio capture is owned by [DongleConnector] (via [OmiConnector]); this
/// controller never opens a second BLE connection or duplicates recording flow.
class DongleControlController extends ChangeNotifier {
  DongleControlController({
    required this._transport,
    DongleFirmwareUpdater? updater,
  }) : _updater = updater ?? DongleFirmwareUpdater();

  final WearableTransport _transport;
  final DongleFirmwareUpdater _updater;

  StreamSubscription<List<int>>? _statusSub;
  StreamSubscription<List<int>>? _scanSub;
  StreamSubscription<List<int>>? _otaReplySub;
  Completer<String>? _pendingOtaReply;

  DongleStatus? _status;
  final Map<String, DongleHeadphone> _discovered = <String, DongleHeadphone>{};
  DongleOtaProgress _ota = const DongleOtaProgress();
  DongleFirmwareRelease? _availableUpdate;
  bool _checkingUpdate = false;
  bool _upToDate = false;
  bool _busy = false;
  bool _disposed = false;
  String _error = '';

  DongleStatus? get status => _status;
  bool get isBusy => _busy;
  bool get isScanningHeadphones => _status?.scanning ?? false;
  DongleOtaProgress get ota => _ota;
  DongleFirmwareRelease? get availableUpdate => _availableUpdate;
  bool get isCheckingUpdate => _checkingUpdate;
  bool get isUpToDate => _upToDate;
  String get error => _error;

  bool get hasControlService => _transport.hasCharacteristic(
    DongleProtocol.serviceUuid,
    DongleProtocol.commandUuid,
  );

  /// Discovered headphones merged with the currently connected/saved pair so
  /// the active headset is always visible even without running a scan.
  List<DongleHeadphone> get headphones {
    final result = <String, DongleHeadphone>{};
    final current = _status;
    if (current != null && current.hasSavedHeadset) {
      result[current.headsetMac] = DongleHeadphone(
        mac: current.headsetMac,
        name: current.headsetName,
        connected: current.btConnected,
      );
    }
    for (final entry in _discovered.entries) {
      final isCurrent =
          current != null &&
          current.btConnected &&
          current.headsetMac.toLowerCase() == entry.key.toLowerCase();
      result[entry.key] = DongleHeadphone(
        mac: entry.value.mac,
        name: entry.value.name.isNotEmpty
            ? entry.value.name
            : (result[entry.key]?.name ?? ''),
        rssi: entry.value.rssi,
        connected: isCurrent,
      );
    }
    final list = result.values.toList();
    list.sort((a, b) {
      if (a.connected != b.connected) return a.connected ? -1 : 1;
      return b.rssi.compareTo(a.rssi);
    });
    return list;
  }

  Future<void> attach() async {
    if (!hasControlService) return;
    await refreshStatus();
    if (_transport.hasCharacteristic(
      DongleProtocol.serviceUuid,
      DongleProtocol.statusUuid,
    )) {
      _statusSub =
          (await _transport.characteristicStream(
            DongleProtocol.serviceUuid,
            DongleProtocol.statusUuid,
          )).listen((bytes) {
            final parsed = DongleStatus.tryDecode(bytes);
            if (parsed != null) {
              _status = parsed;
              _notify();
            }
          });
    }
    if (_transport.hasCharacteristic(
      DongleProtocol.serviceUuid,
      DongleProtocol.scanUuid,
    )) {
      _scanSub =
          (await _transport.characteristicStream(
            DongleProtocol.serviceUuid,
            DongleProtocol.scanUuid,
          )).listen((bytes) {
            final item = DongleHeadphone.tryDecode(bytes);
            if (item == null) return;
            final existing = _discovered[item.mac];
            if (existing == null ||
                (item.name.isNotEmpty && existing.name.isEmpty) ||
                item.rssi != existing.rssi) {
              _discovered[item.mac] = DongleHeadphone(
                mac: item.mac,
                name: item.name.isNotEmpty ? item.name : (existing?.name ?? ''),
                rssi: item.rssi,
              );
              _notify();
            }
          });
    }
  }

  Future<void> refreshStatus() async {
    if (!_transport.hasCharacteristic(
      DongleProtocol.serviceUuid,
      DongleProtocol.statusUuid,
    )) {
      return;
    }
    try {
      final raw = await _transport.readCharacteristic(
        DongleProtocol.serviceUuid,
        DongleProtocol.statusUuid,
      );
      final parsed = DongleStatus.tryDecode(raw);
      if (parsed != null) {
        _status = parsed;
        _notify();
      }
    } catch (_) {
      // Status read is best-effort; notifications will refresh once ready.
    }
  }

  Future<void> startHeadphoneScan() async {
    _discovered.clear();
    await _sendCommand('scan');
  }

  Future<void> stopHeadphoneScan() => _sendCommand('scan_stop');

  Future<void> connectHeadphone(String mac) => _sendCommand('connect $mac');

  Future<void> disconnectHeadphone() => _sendCommand('disconnect');

  Future<void> forgetHeadphone() async {
    _discovered.clear();
    await _sendCommand('forget');
  }

  Future<void> setMode(DongleAudioMode mode) =>
      _sendCommand('mode ${mode.wireValue}');

  Future<void> reboot() => _sendCommand('reboot');

  /// Checks the rolling `dongle-firmware-latest` release manifest.
  Future<void> checkForUpdate() async {
    if (_checkingUpdate || _ota.isActive) return;
    _checkingUpdate = true;
    _upToDate = false;
    _error = '';
    _notify();
    try {
      final latest = await _updater.fetchLatest();
      final current = _status?.firmwareVersion.trim() ?? '';
      if (current.isNotEmpty && current == latest.version) {
        _availableUpdate = null;
        _upToDate = true;
      } else {
        _availableUpdate = latest;
        _upToDate = false;
      }
    } catch (error) {
      _error = error.toString();
    } finally {
      _checkingUpdate = false;
      _notify();
    }
  }

  /// Downloads the verified latest release and installs it over BLE OTA.
  Future<bool> downloadAndInstallUpdate({int chunkSize = 240}) async {
    final release = _availableUpdate;
    if (release == null || _ota.isActive) return false;
    _error = '';
    _ota = const DongleOtaProgress(phase: DongleOtaPhase.preparing);
    _notify();
    try {
      final bytes = await _updater.downloadAndVerify(release);
      _ota = const DongleOtaProgress();
      final ok = await installFirmware(bytes, chunkSize: chunkSize);
      if (ok) {
        _availableUpdate = null;
      }
      return ok;
    } catch (error) {
      _ota = DongleOtaProgress(
        phase: DongleOtaPhase.failed,
        error: error.toString(),
      );
      _notify();
      return false;
    }
  }

  Future<void> _sendCommand(String command) async {
    if (!hasControlService) return;
    _busy = true;
    _error = '';
    _notify();
    try {
      await _transport.writeCharacteristic(
        DongleProtocol.serviceUuid,
        DongleProtocol.commandUuid,
        encodeDongleCommand(command),
      );
      await refreshStatus();
    } catch (error) {
      _error = error.toString();
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Pushes a firmware `.bin` image to the dongle over BLE with SHA-256
  /// verification. The dongle's bootloader rolls back automatically if the new
  /// image does not confirm itself within 60 seconds.
  Future<bool> installFirmware(Uint8List image, {int chunkSize = 240}) async {
    if (_ota.isActive || image.isEmpty) return false;
    if (!_transport.hasCharacteristic(
          DongleProtocol.serviceUuid,
          DongleProtocol.otaControlUuid,
        ) ||
        !_transport.hasCharacteristic(
          DongleProtocol.serviceUuid,
          DongleProtocol.otaDataUuid,
        )) {
      _ota = const DongleOtaProgress(
        phase: DongleOtaPhase.failed,
        error: 'OTA service unavailable on this dongle.',
      );
      _notify();
      return false;
    }

    _error = '';
    _ota = DongleOtaProgress(
      phase: DongleOtaPhase.preparing,
      totalBytes: image.length,
    );
    _notify();

    try {
      await _otaReplySub?.cancel();
      _otaReplySub =
          (await _transport.characteristicStream(
            DongleProtocol.serviceUuid,
            DongleProtocol.otaControlUuid,
          )).listen((bytes) {
            final text = utf8.decode(bytes, allowMalformed: true).trim();
            final pending = _pendingOtaReply;
            if (pending != null && !pending.isCompleted) {
              pending.complete(text);
            }
          });

      final digest = sha256.convert(image).toString();
      final beginReply = await _writeOtaControl(
        'BEGIN ${image.length} $digest',
      );
      if (!beginReply.startsWith('OK')) {
        throw StateError(beginReply);
      }

      _ota = DongleOtaProgress(
        phase: DongleOtaPhase.uploading,
        totalBytes: image.length,
      );
      _notify();

      var sent = 0;
      var chunksSincePace = 0;
      while (sent < image.length) {
        final end = (sent + chunkSize).clamp(0, image.length);
        final slice = Uint8List.sublistView(image, sent, end);
        await _transport.writeCharacteristic(
          DongleProtocol.serviceUuid,
          DongleProtocol.otaDataUuid,
          slice,
          withoutResponse: true,
        );
        sent = end;
        chunksSincePace += 1;
        if (chunksSincePace >= 16 || sent == image.length) {
          chunksSincePace = 0;
          _ota = DongleOtaProgress(
            phase: DongleOtaPhase.uploading,
            sentBytes: sent,
            totalBytes: image.length,
          );
          _notify();
          await Future<void>.delayed(const Duration(milliseconds: 12));
        }
      }

      _ota = DongleOtaProgress(
        phase: DongleOtaPhase.verifying,
        sentBytes: image.length,
        totalBytes: image.length,
      );
      _notify();

      final commitReply = await _writeOtaControl(
        'COMMIT',
        timeout: const Duration(seconds: 20),
      );
      if (!commitReply.startsWith('OK')) {
        throw StateError(commitReply);
      }

      _ota = DongleOtaProgress(
        phase: DongleOtaPhase.complete,
        sentBytes: image.length,
        totalBytes: image.length,
      );
      _notify();
      return true;
    } catch (error) {
      try {
        await _transport.writeCharacteristic(
          DongleProtocol.serviceUuid,
          DongleProtocol.otaControlUuid,
          encodeDongleCommand('ABORT'),
        );
      } catch (_) {
        // Best-effort abort if the link already dropped.
      }
      _ota = DongleOtaProgress(
        phase: DongleOtaPhase.failed,
        sentBytes: _ota.sentBytes,
        totalBytes: image.length,
        error: error.toString(),
      );
      _notify();
      return false;
    } finally {
      await _otaReplySub?.cancel();
      _otaReplySub = null;
      _pendingOtaReply = null;
    }
  }

  Future<String> _writeOtaControl(
    String cmd, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final completer = Completer<String>();
    _pendingOtaReply = completer;
    await _transport.writeCharacteristic(
      DongleProtocol.serviceUuid,
      DongleProtocol.otaControlUuid,
      encodeDongleCommand(cmd),
    );
    return completer.future.timeout(timeout);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_statusSub?.cancel());
    unawaited(_scanSub?.cancel());
    unawaited(_otaReplySub?.cancel());
    super.dispose();
  }
}

/// Wearable connector for the NeoRecall Dongle.
///
/// Reuses [OmiConnector] for live Opus/PCM8 audio streaming and adds
/// [control] for Bluetooth Classic headphone pairing, mode switching, and BLE
/// OTA over the same BLE link.
class DongleConnector extends OmiConnector {
  DongleConnector({required super.device, required super.transport})
    : control = DongleControlController(transport: transport);

  final DongleControlController control;

  @override
  Future<void> onConnected() async {
    await super.onConnected();
    await control.attach();
  }

  @override
  Future<void> dispose() async {
    control.dispose();
    await super.dispose();
  }
}
