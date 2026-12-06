import 'package:mantra_japa_counter/core/utils/mala.dart';
import 'package:mantra_japa_counter/l10n/app_localizations.dart';

/// Joins parts of one label line, e.g. "15 chants · 0 malas".
const String labelSeparator = ' · ';

/// Finished malas in [count]: "0 malas" (English, Malayalam). A language that
/// translates malaChantsIn also adds the chants of the unfinished mala
/// (Sanskrit: "0 मालाः पूर्णाः · अस्यां मालायां 15").
///
/// Counts only *finished* malas (floor), so 15 chants never reads as
/// "1 mala". Returns an empty string when [malaSize] is 0 (no mala count);
/// callers hide the mala text then.
String malaDoneText(AppLocalizations l, int count, int malaSize) =>
    malaDoneParts(l, count, malaSize).join(labelSeparator);

/// The parts of [malaDoneText] without the separator: one part (`["0 malas"]`),
/// or two when the language shows the unfinished mala too. Empty when
/// [malaSize] is 0. Lets a layout break the line only between the parts.
List<String> malaDoneParts(AppLocalizations l, int count, int malaSize) {
  if (malaSize <= 0) return const [];
  final safe = count < 0 ? 0 : count;
  return _splitParts(l, malasOf(safe, malaSize), chantsOf(safe, malaSize));
}

/// Same wording as [malaDoneText], from an already split [malas] and
/// [chants] (e.g. the values stored on a session).
String malaSplitText(AppLocalizations l, int malas, int chants) =>
    _splitParts(l, malas, chants).join(labelSeparator);

List<String> _splitParts(AppLocalizations l, int malas, int chants) {
  // A language may leave malaChantsIn empty to show finished malas only
  // (English "0 malas", Malayalam "0 മാല").
  final inPart = chants > 0 ? l.malaChantsIn(chants) : '';
  return [l.malasDone(malas), if (inPart.isNotEmpty) inPart];
}

/// Finished malas in [count] against the malas [goal] needs:
/// "0/10 malas".
///
/// The target rounds *up* ([malaForCount]), so a goal of 1,000 chants asks
/// for 10 malas. Returns an empty string when [malaSize] is 0.
String malaGoalText(AppLocalizations l, int count, int goal, int malaSize) {
  if (malaSize <= 0) return '';
  final safe = count < 0 ? 0 : count;
  return l.malaGoalDone(malasOf(safe, malaSize), malaForCount(goal, malaSize));
}

/// A time length for History: "45 s", "12 min" or "1 h 5 min".
String durationText(AppLocalizations l, int ms) {
  final totalSeconds = ms < 0 ? 0 : ms ~/ 1000;
  final minutes = totalSeconds ~/ 60;
  final hours = minutes ~/ 60;
  if (hours > 0) return l.durationHoursMinutes(hours, minutes % 60);
  if (minutes > 0) return l.durationMinutes(minutes);
  return l.secondsShort(totalSeconds);
}
