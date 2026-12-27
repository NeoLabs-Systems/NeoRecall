import 'dart:convert';
import 'dart:typed_data';

/// Wire contract for the NeoRecall Dongle control & BLE OTA service.
///
/// Mirrors `hardware/neorecall-dongle/firmware/main/nr_ble_gatt.c`,
/// `core/nr_ctl_proto.c`, and `core/nr_ota_proto.c`.
/// Audio capture itself reuses the standard Omi BLE audio service so there is
/// no duplicate audio transport or decoder path.
class DongleProtocol {
  const DongleProtocol._();

  static const String serviceUuid = '6e4d1000-9b3f-4f2a-8d21-1c7a5f0b9e11';
  static const String statusUuid = '6e4d1001-9b3f-4f2a-8d21-1c7a5f0b9e11';
  static const String commandUuid = '6e4d1002-9b3f-4f2a-8d21-1c7a5f0b9e11';
  static const String scanUuid = '6e4d1003-9b3f-4f2a-8d21-1c7a5f0b9e11';
  static const String otaControlUuid = '6e4d1004-9b3f-4f2a-8d21-1c7a5f0b9e11';
  static const String otaDataUuid = '6e4d1005-9b3f-4f2a-8d21-1c7a5f0b9e11';

  static const String advertisedNamePrefix = 'NeoRecall Dongle';
}

enum DongleAudioMode {
  auto('auto'),
  a2dp('a2dp'),
  hfp('hfp');

  const DongleAudioMode(this.wireValue);
  final String wireValue;

  static DongleAudioMode fromWire(Object? raw) => switch (raw) {
    'a2dp' => DongleAudioMode.a2dp,
    'hfp' => DongleAudioMode.hfp,
    _ => DongleAudioMode.auto,
  };
}

/// Live snapshot reported by the dongle's status characteristic.
class DongleStatus {
  const DongleStatus({
    this.btConnected = false,
    this.a2dpStreaming = false,
    this.hfpActive = false,
    this.scanning = false,
    this.usbSpeakerActive = false,
    this.usbMicActive = false,
    this.bleStreaming = false,
    this.mode = DongleAudioMode.auto,
    this.headsetMac = '',
    this.headsetName = '',
    this.firmwareVersion = '',
  });

  final bool btConnected;
  final bool a2dpStreaming;
  final bool hfpActive;
  final bool scanning;
  final bool usbSpeakerActive;
  final bool usbMicActive;
  final bool bleStreaming;
  final DongleAudioMode mode;
  final String headsetMac;
  final String headsetName;
  final String firmwareVersion;

  bool get hasSavedHeadset =>
      headsetMac.isNotEmpty && headsetMac != '00:00:00:00:00:00';

  bool get usbAudioActive => usbSpeakerActive || usbMicActive;

  static DongleStatus? tryDecode(List<int> bytes) {
    if (bytes.isEmpty) return null;
    try {
      final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      if (decoded is! Map<String, Object?>) return null;
      return DongleStatus(
        btConnected: decoded['bt'] == true,
        a2dpStreaming: decoded['a2dp'] == true,
        hfpActive: decoded['hfp'] == true,
        scanning: decoded['scan'] == true,
        usbSpeakerActive: decoded['uspk'] == true,
        usbMicActive: decoded['umic'] == true,
        bleStreaming: decoded['ble'] == true,
        mode: DongleAudioMode.fromWire(decoded['mode']),
        headsetMac: decoded['mac'] is String ? decoded['mac']! as String : '',
        headsetName: decoded['name'] is String
            ? decoded['name']! as String
            : '',
        firmwareVersion: decoded['fw'] is String
            ? decoded['fw']! as String
            : '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// One Bluetooth Classic headphone discovered during a dongle inquiry scan.
class DongleHeadphone {
  const DongleHeadphone({
    required this.mac,
    required this.name,
    this.rssi = -127,
    this.connected = false,
  });

  final String mac;
  final String name;
  final int rssi;
  final bool connected;

  String get displayName => name.trim().isNotEmpty ? name.trim() : mac;

  static DongleHeadphone? tryDecode(List<int> bytes) {
    if (bytes.isEmpty) return null;
    try {
      final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      if (decoded is! Map<String, Object?>) return null;
      final mac = decoded['mac'];
      if (mac is! String || mac.isEmpty) return null;
      return DongleHeadphone(
        mac: mac,
        name: decoded['name'] is String ? decoded['name']! as String : '',
        rssi: decoded['rssi'] is int ? decoded['rssi']! as int : -127,
      );
    } catch (_) {
      return null;
    }
  }
}

enum DongleOtaPhase { idle, preparing, uploading, verifying, complete, failed }

class DongleOtaProgress {
  const DongleOtaProgress({
    this.phase = DongleOtaPhase.idle,
    this.sentBytes = 0,
    this.totalBytes = 0,
    this.error = '',
  });

  final DongleOtaPhase phase;
  final int sentBytes;
  final int totalBytes;
  final String error;

  bool get isActive =>
      phase == DongleOtaPhase.preparing ||
      phase == DongleOtaPhase.uploading ||
      phase == DongleOtaPhase.verifying;

  double? get fraction =>
      totalBytes > 0 ? (sentBytes / totalBytes).clamp(0.0, 1.0) : null;
}

/// Encodes an ASCII command for the dongle control or OTA control channel.
Uint8List encodeDongleCommand(String text) =>
    Uint8List.fromList(utf8.encode(text));
