abstract final class PeriodicInterestRate {
  // Match the precision of the saved loan rate (numeric(9,6)).
  static final _decimal = RegExp(r'^([0-9]+(\.[0-9]{1,6})?|\.[0-9]{1,6})$');
  static final _khmerDigit = RegExp(r'[០-៩]');

  static double? tryParse(String value) {
    final decimal = value.trim().replaceAllMapped(
      _khmerDigit,
      (match) => (match[0]!.codeUnitAt(0) - '០'.codeUnitAt(0)).toString(),
    );
    if (!_decimal.hasMatch(decimal)) return null;
    final rate = double.tryParse(decimal);
    return rate != null && isValid(rate) ? rate : null;
  }

  static bool isValid(double rate) =>
      rate >= 0 &&
      rate <= 999.999999 &&
      rate == double.parse(rate.toStringAsFixed(6));

  static String format(double rate) =>
      rate.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
}
