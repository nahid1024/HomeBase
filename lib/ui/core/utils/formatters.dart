abstract final class HomeBaseFormatters {
  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String formatDateHeader(DateTime dt) {
    final weekday = _weekdays[dt.weekday - 1];
    final month = _months[dt.month - 1];
    return '$weekday, $month ${dt.day}';
  }

  static String formatClock(DateTime dt, {required bool use24Hour}) {
    final minute = dt.minute.toString().padLeft(2, '0');
    if (use24Hour) {
      final hour = dt.hour.toString().padLeft(2, '0');
      return '$hour:$minute';
    }
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final rawHour = dt.hour % 12;
    final hour12 = (rawHour == 0 ? 12 : rawHour).toString().padLeft(2, '0');
    return '$hour12:$minute $amPm';
  }

  static String formatMmSs(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final mins = (safe ~/ 60).toString().padLeft(2, '0');
    final secs = (safe % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  static String formatCurrency(
    double amount,
    String symbol, {
    bool showDecimals = true,
    bool signed = false,
  }) {
    final isNegative = amount < 0;
    final absVal = amount.abs();
    final fixed = showDecimals
        ? absVal.toStringAsFixed(2)
        : absVal.round().toString();
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buffer = StringBuffer();
    for (int i = 0; i < intPart.length; i++) {
      final fromRight = intPart.length - i;
      if (i > 0 && fromRight % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(intPart[i]);
    }
    final formattedNumber = parts.length > 1 ? '$buffer.${parts[1]}' : '$buffer';
    if (signed) {
      final prefix = isNegative ? '-' : '+';
      return '$prefix$symbol$formattedNumber';
    }
    return isNegative
        ? '-$symbol$formattedNumber'
        : '$symbol$formattedNumber';
  }
}
