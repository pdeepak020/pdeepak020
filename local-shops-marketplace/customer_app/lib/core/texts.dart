import 'package:intl/intl.dart';

String localizedText(String english, String hindi, {required bool useHindi}) =>
    useHindi ? hindi : english;

/// Rs 1,238, with paise only when there are any.
String formatRupees(int paise) {
  final rupees = NumberFormat.decimalPattern('en_IN').format(paise ~/ 100);
  final remainder = paise.remainder(100);
  return remainder == 0
      ? 'Rs $rupees'
      : 'Rs $rupees.${remainder.toString().padLeft(2, '0')}';
}

int? _minutesOfDay(String time) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(time);
  return match == null
      ? null
      : int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
}

/// 22:00 becomes 10 PM.
String friendlyTime(String time) {
  final minutes = _minutesOfDay(time);
  if (minutes == null) return time;
  final hour = minutes ~/ 60 % 24;
  final minute = minutes % 60;
  return '${hour % 12 == 0 ? 12 : hour % 12}'
      '${minute == 0 ? '' : ':${minute.toString().padLeft(2, '0')}'}'
      ' ${hour < 12 ? 'AM' : 'PM'}';
}

/// Whether a shop is open at [now]. Also handles closing after midnight.
bool isOpenAt(String opens, String closes, DateTime now) {
  final start = _minutesOfDay(opens);
  final end = _minutesOfDay(closes);
  if (start == null || end == null) return false;
  final current = now.hour * 60 + now.minute;
  return start <= end
      ? current >= start && current < end
      : current >= start || current < end;
}

/// A shop without reviews has a rating of zero.
String ratingLabel(double rating, {required bool useHindi}) => rating > 0
    ? rating.toStringAsFixed(1)
    : localizedText('New', 'नई', useHindi: useHindi);

/// Picks the text for the language in use.
typedef Tr = String Function(String english, String hindi);

Tr trFor(bool useHindi) =>
    (english, hindi) => useHindi ? hindi : english;

/// 24-hour clock time on this phone, such as 18:05.
String clockTime(DateTime? value) =>
    value == null ? '—' : DateFormat('HH:mm').format(value.toLocal());

/// A quantity without a needless decimal part.
String formatQuantity(num value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

/// Paise from a typed rupee amount, or null when it isn't a valid amount.
int? parseRupees(String text) {
  final match = RegExp(r'^(\d{1,7})(?:\.(\d{1,2}))?$').firstMatch(text.trim());
  if (match == null) return null;
  return int.parse(match.group(1)!) * 100 +
      int.parse((match.group(2) ?? '').padRight(2, '0'));
}
