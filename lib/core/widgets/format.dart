import 'package:intl/intl.dart';

String money(dynamic a, {String currency = 'RWF'}) {
  if (a == null) return '—';
  final v = a is num ? a.toDouble() : double.tryParse(a.toString()) ?? 0;
  final cur = currency.toUpperCase();
  return NumberFormat.currency(
    locale: 'en_US',
    symbol: cur == 'RWF' ? 'RWF ' : '$cur ',
    decimalDigits: cur == 'RWF' ? 0 : 2,
  ).format(v);
}

String dateTime(DateTime? d) => d == null ? '—' : DateFormat('MMM d, HH:mm').format(d.toLocal());

String relative(DateTime? d) {
  if (d == null) return '—';
  final x = DateTime.now().difference(d);
  if (x.inSeconds < 60) return '${x.inSeconds}s ago';
  if (x.inMinutes < 60) return '${x.inMinutes}m ago';
  if (x.inHours < 24) return '${x.inHours}h ago';
  return '${x.inDays}d ago';
}

/// Countdown for job offers, which expire ~15 minutes after dispatch.
String countdown(DateTime? until) {
  if (until == null) return '—';
  final s = until.difference(DateTime.now()).inSeconds;
  if (s <= 0) return 'expired';
  final m = s ~/ 60;
  final r = s % 60;
  return '$m:${r.toString().padLeft(2, '0')}';
}

String titleCase(String s) => s
    .replaceAll('_', ' ')
    .split(' ')
    .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');
