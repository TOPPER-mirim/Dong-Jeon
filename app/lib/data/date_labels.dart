/// 날짜·시각 표시 (intl 없이). 화면 문구는 디자인 기준이에요.
library;

/// "2026.11.18"
String dotDate(DateTime d) => '${d.year}.${_two(d.month)}.${_two(d.day)}';

/// "오후 8:34", "오전 12:05"
String koreanTime(DateTime d) {
  final pm = d.hour >= 12;
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${pm ? '오후' : '오전'} $hour:${_two(d.minute)}';
}

/// 날짜만 (시각 0시)
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// 이번 주 월요일 0시
DateTime startOfWeek(DateTime now) =>
    dateOnly(now).subtract(Duration(days: now.weekday - DateTime.monday));

String _two(int n) => n.toString().padLeft(2, '0');
