import 'package:material_ui/material_ui.dart';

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

  static String formatTimeOfDay(TimeOfDay time, {required bool use24Hour}) {
    final minute = time.minute.toString().padLeft(2, '0');
    if (use24Hour) {
      final hour = time.hour.toString().padLeft(2, '0');
      return '$hour:$minute';
    }
    final amPm = time.hour >= 12 ? 'PM' : 'AM';
    final rawHour = time.hour % 12;
    final hour12 = (rawHour == 0 ? 12 : rawHour).toString().padLeft(2, '0');
    return '$hour12:$minute $amPm';
  }

  static String formatShortDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diffDays = target.difference(today).inDays;
    if (diffDays == 0) return 'Today';
    if (diffDays == 1) return 'Tomorrow';
    final month = _months[dt.month - 1];
    return '$month ${dt.day}';
  }

  static String formatReminder(DateTime dt, {required bool use24Hour}) {
    return '${formatShortDate(dt)}, ${formatClock(dt, use24Hour: use24Hour)}';
  }

  static String formatMmSs(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final mins = (safe ~/ 60).toString().padLeft(2, '0');
    final secs = (safe % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  static String formatDurationCompact(Duration duration) {
    final total = duration.inSeconds.clamp(0, 359999);
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final parts = <String>[];
    if (hours > 0) {
      parts.add('${hours}h');
      if (minutes > 0 || seconds > 0) parts.add('${minutes}m');
      if (seconds > 0) parts.add('${seconds}s');
    } else if (minutes > 0) {
      parts.add('${minutes}m');
      if (seconds > 0) parts.add('${seconds}s');
    } else {
      parts.add('${seconds}s');
    }
    return parts.join(' ');
  }

  static String formatWeekdays(List<int> weekdays) {
    final clean =
        weekdays.where((d) => d >= 1 && d <= 7).toSet().toList()..sort();
    if (clean.isEmpty) return '';
    if (clean.length == 7) return 'Every day';
    if (clean.length == 5 &&
        clean[0] == 1 &&
        clean[1] == 2 &&
        clean[2] == 3 &&
        clean[3] == 4 &&
        clean[4] == 5) {
      return 'Weekdays';
    }
    if (clean.length == 2 && clean[0] == 6 && clean[1] == 7) {
      return 'Weekends';
    }
    return clean.map((d) => _weekdays[d - 1]).join(', ');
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
