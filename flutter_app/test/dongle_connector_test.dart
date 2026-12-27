import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';
import 'package:neorecall/main_theme.dart';
import 'package:neorecall/src/devices/ble/gatt_connector_transport.dart';
import 'package:neorecall/src/devices/ble/gatt_transport.dart';
import 'package:neorecall/src/devices/dongle/dongle_connector.dart';
import 'package:neorecall/src/devices/dongle/dongle_firmware_updater.dart';
import 'package:neorecall/src/devices/dongle/dongle_protocol.dart';
import 'package:neorecall/src/devices/dongle/ui/dongle_control_section.dart';
import 'package:neorecall/src/devices/omi/device_factory.dart';
import 'package:neorecall/src/devices/omi/device_models.dart';
import 'package:neorecall/src/devices/omi/omi_connector.dart';

class _FakeDongleTransport implements WearableTransport {
  final StreamController<bool> _conn = StreamController<bool>.broadcast();
  final StreamController<List<int>> statusStream =
      StreamController<List<int>>.broadcast();
  final StreamController<List<int>> scanStream =
      StreamController<List<int>>.broadcast();
  final StreamController<List<int>> otaReplyStream =
      StreamController<List<int>>.broadcast();

  final List<String> writtenCommands = <String>[];
  final List<String> writtenOtaControls = <String>[];
  final List<int> writtenOtaData = <int>[];

  String statusJson =
      '{"bt":true,"a2dp":true,"hfp":false,"scan":false,'
      '"uspk":true,"umic":false,"ble":true,"mode":"auto",'
      '"mac":"AA:BB:CC:DD:EE:FF","name":"Sony WH-1000XM5","fw":"0.1.0"}';

  bool failOtaCommit = false;

  @override
  String get deviceId => 'dongle-1';

  @override
  Stream<bool> get connectionStateStream => _conn.stream;

  @override
  List<GattDiscoveredCharacteristic> get discoveredCharacteristics =>
      const <GattDiscoveredCharacteristic>[];

  @override
  bool hasCharacteristic(String serviceUuid, String characteristicUuid) {
    final svc = serviceUuid.toLowerCase();
    final chr = characteristicUuid.toLowerCase();
    if (svc == WearableDeviceUuids.omiService) {
      return chr == WearableDeviceUuids.omiAudioData ||
          chr == WearableDeviceUuids.omiAudioCodec;
    }
    if (svc == DongleProtocol.serviceUuid) {
      return chr == DongleProtocol.statusUuid ||
          chr == DongleProtocol.commandUuid ||
          chr == DongleProtocol.scanUuid ||
          chr == DongleProtocol.otaControlUuid ||
          chr == DongleProtocol.otaDataUuid;
    }
    return false;
  }

  @override
  Future<void> connect({
    bool requiresPairing = false,
    Duration timeout = const Duration(seconds: 30),
  }) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<List<int>> readCharacteristic(
    String serviceUuid,
    String characteristicUuid,
  ) async {
    if (characteristicUuid.toLowerCase() == WearableDeviceUuids.omiAudioCodec) {
      return const <int>[21];
    }
    if (characteristicUuid.toLowerCase() == DongleProtocol.statusUuid) {
      return utf8.encode(statusJson);
    }
    return const <int>[];
  }

  @override
  Future<void> writeCharacteristic(
    String serviceUuid,
    String characteristicUuid,
    List<int> value, {
    bool withoutResponse = false,
  }) async {
    final chr = characteristicUuid.toLowerCase();
    if (chr == DongleProtocol.commandUuid) {
      writtenCommands.add(utf8.decode(value));
    } else if (chr == DongleProtocol.otaControlUuid) {
      final cmd = utf8.decode(value);
      writtenOtaControls.add(cmd);
      if (cmd.startsWith('BEGIN ')) {
        scheduleMicrotask(() => otaReplyStream.add(utf8.encode('OK ready')));
      } else if (cmd == 'COMMIT') {
        scheduleMicrotask(
          () => otaReplyStream.add(
            utf8.encode(failOtaCommit ? 'ERR sha256_mismatch' : 'OK committed'),
          ),
        );
      }
    } else if (chr == DongleProtocol.otaDataUuid) {
      writtenOtaData.addAll(value);
    }
  }

  @override
  Future<Stream<List<int>>> characteristicStream(
    String serviceUuid,
    String characteristicUuid,
  ) async {
    final chr = characteristicUuid.toLowerCase();
    if (chr == DongleProtocol.statusUuid) return statusStream.stream;
    if (chr == DongleProtocol.scanUuid) return scanStream.stream;
    if (chr == DongleProtocol.otaControlUuid) return otaReplyStream.stream;
    return const Stream<List<int>>.empty();
  }

  Future<void> close() async {
    await _conn.close();
    await statusStream.close();
    await scanStream.close();
    await otaReplyStream.close();
  }
}

void main() {
  test('classifies NeoRecall Dongle and reuses OmiConnector audio path', () {
    final byName = DiscoveredWearable.classify(
      name: 'NeoRecall Dongle',
      serviceUuids: const <String>[WearableDeviceUuids.omiService],
    );
    final byUuid = DiscoveredWearable.classify(
      name: 'Unknown',
      serviceUuids: const <String>[DongleProtocol.serviceUuid],
    );
    expect(byName, WearableDeviceType.neorecallDongle);
    expect(byUuid, WearableDeviceType.neorecallDongle);

    final transport = _FakeDongleTransport();
    final connector = createWearableConnector(
      const DiscoveredWearable(
        id: 'dongle-1',
        name: 'NeoRecall Dongle',
        type: WearableDeviceType.neorecallDongle,
        rssi: -45,
      ),
      transport,
    );
    expect(connector, isA<DongleConnector>());
    expect(connector, isA<OmiConnector>());
    addTearDown(() async {
      await connector.dispose();
      await transport.close();
    });
  });

  test('parses firmware status JSON and executes BLE control + OTA', () async {
    final transport = _FakeDongleTransport();
    final control = DongleControlController(transport: transport);
    addTearDown(() async {
      control.dispose();
      await transport.close();
    });

    await control.attach();
    expect(control.status?.btConnected, isTrue);
    expect(control.status?.headsetName, 'Sony WH-1000XM5');
    expect(control.status?.firmwareVersion, '0.1.0');
    expect(control.headphones.single.connected, isTrue);

    await control.setMode(DongleAudioMode.hfp);
    expect(transport.writtenCommands, contains('mode hfp'));

    transport.scanStream.add(
      utf8.encode(
        '{"mac":"11:22:33:44:55:66","rssi":-52,"name":"AirPods Pro"}',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(control.headphones.map((h) => h.displayName), contains('AirPods Pro'));

    final firmware = Uint8List.fromList(List<int>.generate(500, (i) => i & 0xFF));
    final expectedSha = sha256.convert(firmware).toString();
    final ok = await control.installFirmware(firmware, chunkSize: 120);
    expect(ok, isTrue);
    expect(control.ota.phase, DongleOtaPhase.complete);
    expect(transport.writtenOtaControls.first, 'BEGIN 500 $expectedSha');
    expect(transport.writtenOtaControls.last, 'COMMIT');
    expect(transport.writtenOtaData, firmware);
  });

  testWidgets('DongleControlSection renders status, mode, headphones and OTA', (
    WidgetTester tester,
  ) async {
    final transport = _FakeDongleTransport();
    final control = DongleControlController(transport: transport);
    await control.attach();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildNeoRecallTheme(Brightness.dark),
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DongleControlSection(dongle: control),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('USB audio active'), findsOneWidget);
    expect(find.text('A2DP'), findsOneWidget);
    expect(find.text('Sony WH-1000XM5'), findsOneWidget);
    expect(find.text('Check for updates'), findsOneWidget);
    expect(find.text('Install local file (.bin)'), findsOneWidget);

    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
    expect(transport.writtenCommands, contains('mode hfp'));

    control.dispose();
    await transport.close();
  });

  test('checks online OTA manifest, verifies SHA-256, and flashes over BLE', () async {
    final firmware = Uint8List.fromList(List<int>.generate(320, (i) => i ^ 0x5A));
    final goodSha = sha256.convert(firmware).toString();

    final mockHttp = MockClient((http.Request req) async {
      if (req.url.path.endsWith('manifest.json')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'version': '0.2.0',
            'sha256': goodSha,
            'url': 'https://example.com/neorecall_dongle.bin',
          }),
          200,
        );
      }
      return http.Response.bytes(firmware, 200);
    });

    final transport = _FakeDongleTransport();
    final control = DongleControlController(
      transport: transport,
      updater: DongleFirmwareUpdater(client: mockHttp),
    );
    addTearDown(() async {
      control.dispose();
      await transport.close();
    });

    await control.attach();
    await control.checkForUpdate();
    expect(control.availableUpdate?.version, '0.2.0');
    expect(control.isUpToDate, isFalse);

    final ok = await control.downloadAndInstallUpdate(chunkSize: 120);
    expect(ok, isTrue);
    expect(control.ota.phase, DongleOtaPhase.complete);
    expect(control.availableUpdate, isNull);
    expect(transport.writtenOtaData, firmware);
  });
}
