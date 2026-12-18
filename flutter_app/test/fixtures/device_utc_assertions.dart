import 'package:neorecall/src/devices/omi/wearable_capture_time.dart';

/// Standalone on the Dart VM so these assertions can also run under different
/// host timezones without requiring a Flutter engine or a wearable.
void main() {
  final cases = <String, DateTime>{
    '2026-03-29T02:30:00': DateTime.utc(2026, 3, 29, 2, 30),
    '2026-03-08T02:30:00': DateTime.utc(2026, 3, 8, 2, 30),
    '2018-11-04': DateTime.utc(2018, 11, 4),
    '2026-10-25 02:30:00.123456': DateTime.utc(
      2026,
      10,
      25,
      2,
      30,
      0,
      123,
      456,
    ),
    '2026-03-29T02:30:00+02:00': DateTime.utc(2026, 3, 29, 0, 30),
    '2026-03-29T02:30:00-04:00': DateTime.utc(2026, 3, 29, 6, 30),
    '2026-03-29T02:30:00Z': DateTime.utc(2026, 3, 29, 2, 30),
  };
  for (final entry in cases.entries) {
    final actual = WearableCaptureTime.parseDeviceInstant(entry.key);
    if (actual != entry.value || actual?.isUtc != true) {
      throw StateError('${entry.key}: expected ${entry.value}, got $actual');
    }
  }
  for (final input in [null, '', 'not-a-date']) {
    if (WearableCaptureTime.parseDeviceInstant(input) != null) {
      throw StateError('Invalid timestamp accepted');
    }
  }
}
