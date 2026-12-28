import 'package:intl/intl.dart';

String localizedText(String english, String hindi, {required bool useHindi}) =>
    useHindi ? hindi : english;

String formatRupees(int paise) {
  final wholeRupees = paise ~/ 100;
  final remainder = paise.remainder(100);
  return '₹${NumberFormat.decimalPattern('en_IN').format(wholeRupees)}.'
      '${remainder.toString().padLeft(2, '0')}';
}
