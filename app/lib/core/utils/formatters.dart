import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final DateFormat _date = DateFormat('d MMM yyyy');
final DateFormat _dateTime = DateFormat('d MMM yyyy, h:mm a');

String formatDate(DateTime value) => _date.format(value.toLocal());

String formatDateTime(DateTime value) => _dateTime.format(value.toLocal());

/// Whole calendar days from today to [value] in local time (negative = past).
int daysFromToday(DateTime value, [DateTime? now]) {
  final today = DateUtils.dateOnly((now ?? DateTime.now()).toLocal());
  final target = DateUtils.dateOnly(value.toLocal());
  return target.difference(today).inDays;
}

String describeNextReview(DateTime next, [DateTime? now]) {
  final current = now ?? DateTime.now();
  if (!next.isAfter(current)) {
    final overdue = -daysFromToday(next, current);
    if (overdue <= 0) return 'Due now';
    return overdue == 1 ? 'Overdue by 1 day' : 'Overdue by $overdue days';
  }
  final days = daysFromToday(next, current);
  if (days == 0) return 'Due later today';
  if (days == 1) return 'Due tomorrow';
  return 'Due in $days days';
}

String describeExam(DateTime exam, [DateTime? now]) {
  final days = daysFromToday(exam, now);
  if (days < 0) return 'Exam passed';
  if (days == 0) return 'Exam today';
  if (days == 1) return 'Exam tomorrow';
  return 'Exam in $days days';
}

Color colorFromHex(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0x3F51B5;
  return Color(0xFF000000 | value);
}

String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

String describeAgo(DateTime value, [DateTime? now]) {
  final diff = (now ?? DateTime.now()).difference(value);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return diff.inHours == 1 ? '1 hour ago' : '${diff.inHours} hours ago';
  return formatDateTime(value);
}
