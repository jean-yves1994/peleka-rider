import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../auth/presentation/auth_view_model.dart';

class EarningsPoint {
  final String bucket;
  final double earnings;
  final int deliveries;
  const EarningsPoint({required this.bucket, required this.earnings, required this.deliveries});
}

class EarningsSummary {
  final double total;
  final int deliveries;
  final String currency;
  final List<EarningsPoint> series;
  const EarningsSummary({
    required this.total, required this.deliveries,
    required this.currency, required this.series,
  });
}

class EarningsRepository {
  final ApiClient _api;
  EarningsRepository(this._api);

  Future<EarningsSummary> summary(String groupBy) async {
    final now = DateTime.now();
    final from = switch (groupBy) {
      'week' => now.subtract(const Duration(days: 84)),
      'month' => DateTime(now.year - 1, now.month, 1),
      _ => now.subtract(const Duration(days: 30)),
    };

    final res = await _api.get('/api/rider/earnings', query: {
      'from': from.toIso8601String().substring(0, 10),
      'to': now.toIso8601String().substring(0, 10),
      'groupBy': groupBy,
    });

    final data = res['data'];
    double d(v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);
    int i(v) => v == null ? 0 : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

    final rawSeries = (data is Map ? data['series'] ?? data['buckets'] : null);
    final series = <EarningsPoint>[];
    if (rawSeries is List) {
      for (final p in rawSeries) {
        if (p is Map) {
          series.add(EarningsPoint(
            bucket: '${p['bucket'] ?? ''}',
            earnings: d(p['earnings'] ?? p['rider_earnings']),
            deliveries: i(p['deliveries']),
          ));
        }
      }
    }

    // Totals come from the API when present; otherwise derive from the series
    // so the header never disagrees with the chart.
    final totals = data is Map ? data['totals'] ?? data : {};
    return EarningsSummary(
      total: totals is Map && totals['earnings'] != null
          ? d(totals['earnings'])
          : series.fold<double>(0, (s, p) => s + p.earnings),
      deliveries: totals is Map && totals['deliveries'] != null
          ? i(totals['deliveries'])
          : series.fold<int>(0, (s, p) => s + p.deliveries),
      currency: (totals is Map ? totals['currency'] : null)?.toString() ?? 'RWF',
      series: series,
    );
  }
}

final earningsRepositoryProvider =
    Provider<EarningsRepository>((ref) => EarningsRepository(ref.watch(apiClientProvider)));

final earningsProvider =
    FutureProvider.autoDispose.family<EarningsSummary, String>((ref, groupBy) async {
  if (!ref.watch(isAuthenticatedProvider)) {
    return const EarningsSummary(total: 0, deliveries: 0, currency: 'RWF', series: []);
  }
  return ref.watch(earningsRepositoryProvider).summary(groupBy);
});
