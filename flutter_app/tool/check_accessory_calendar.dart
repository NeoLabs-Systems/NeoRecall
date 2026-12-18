// Run with TZ=Europe/Berlin dart tool/check_accessory_calendar.dart.
// Kept separate from Flutter tests so the process timezone is deterministic.
import 'package:neorecall/src/background/widget_calendar.dart';

void main() {
  void expect(bool actual, String message) {
    if (!actual) throw StateError(message);
  }

  final spring = DateTime(2026, 3, 29, 12);
  final autumn = DateTime(2026, 10, 25, 12);
  expect(
    spring.timeZoneOffset == const Duration(hours: 2) &&
        autumn.timeZoneOffset == const Duration(hours: 1),
    'Run this check with TZ=Europe/Berlin',
  );
  for (final (day, length) in [(spring, 23), (autumn, 25)]) {
    final today = widgetDayStart(day);
    final tomorrow = widgetDayStart(day, 1);
    expect(tomorrow.difference(today).inHours == length, 'day length: $day');
    expect(today.hour == 0 && tomorrow.hour == 0, 'not midnight: $day');
    expect(widgetDayStart(tomorrow, -1) == today, 'round trip: $day');
    expect(
      widgetIsDueToday(DateTime(day.year, day.month, day.day, 23, 45), day),
      'late entry missed: $day',
    );
    expect(
      !widgetIsDueToday(tomorrow.add(const Duration(minutes: 15)), day),
      'early tomorrow counted today: $day',
    );
  }
  expect(
    widgetDayStart(DateTime(2027, 1, 1), -1) == DateTime(2026, 12, 31),
    'year boundary',
  );
}
