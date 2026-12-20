/// Start of a local calendar day, including 23- and 25-hour days.
DateTime widgetDayStart(DateTime now, [int offset = 0]) {
  final local = now.toLocal();
  return DateTime(local.year, local.month, local.day + offset);
}

bool widgetIsDueToday(DateTime due, DateTime now) =>
    !due.isBefore(widgetDayStart(now)) && due.isBefore(widgetDayStart(now, 1));
