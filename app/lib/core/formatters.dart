import 'package:intl/intl.dart';

final NumberFormat _moneyFormat = NumberFormat('#,##0.##', 'en');
final DateFormat _timeFormat = DateFormat('HH:mm');
final DateFormat _shortDateFormat = DateFormat('EEE d MMM');
final DateFormat _timestampFormat = DateFormat('d MMM yyyy, HH:mm');

String formatMoney(num value) => '${_moneyFormat.format(value)} MRU';

String formatNumber(num value) => _moneyFormat.format(value);

String formatTime(DateTime value) => _timeFormat.format(value.toLocal());

String formatShortDate(DateTime value) =>
    _shortDateFormat.format(value.toLocal());

String formatTimestamp(DateTime value) =>
    _timestampFormat.format(value.toLocal());

String formatClock(Duration value) {
  final minutes = value.inMinutes;
  final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
