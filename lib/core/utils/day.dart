import 'package:intl/intl.dart';

/// True when [ms] falls on an earlier local calendar day than [nowMs].
///
/// Both values are epoch milliseconds. Uses the device's local time zone,
/// the same way the "today" totals are worked out.
bool isEarlierLocalDay(int ms, int nowMs) {
  final a = DateTime.fromMillisecondsSinceEpoch(ms);
  final b = DateTime.fromMillisecondsSinceEpoch(nowMs);
  return DateTime(
    a.year,
    a.month,
    a.day,
  ).isBefore(DateTime(b.year, b.month, b.day));
}

/// A language-free key for the local calendar day of [ms] (epoch
/// milliseconds), such as `2025-01-06`. Used to group sessions by day; it is
/// never shown to the user.
String localDayKey(int ms) {
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '${dt.year}-$m-$d';
}

/// The day heading shown in history, such as "Jan 6, 2025", in the
/// language of [localeName]. Falls back to English when there is no date
/// data for that language (Sanskrit has none in `intl`).
String formatDayHeading(DateTime day, String localeName) {
  final locale = DateFormat.localeExists(localeName) ? localeName : 'en';
  return DateFormat.yMMMd(locale).format(day);
}
