// lib/utils/date_utils.dart
import 'package:intl/intl.dart';

/// Format a DateTime to "YYYY-MM-DD HH:mm"
String formatDateTime(DateTime dt) {
  return DateFormat('yyyy-MM-dd HH:mm').format(dt);
}

/// Format a Date (no time) to "YYYY-MM-DD 00:00"
String formatDeadlineFromDate(DateTime dateOnly) {
  final dt = DateTime(dateOnly.year, dateOnly.month, dateOnly.day, 0, 0);
  return DateFormat('yyyy-MM-dd HH:mm').format(dt);
}

/// Convenience: if user picks a DateTime (maybe with time), this
/// normalizes it and returns the formatted string.
String formatExpectedEnd(DateTime dt) => formatDateTime(dt);
