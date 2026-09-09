import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/format.dart';
import '../../../core/widgets/peleka_card.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../jobs/data/job_repository.dart';
import '../data/earnings_repository.dart';

/// Earnings + delivery history — riders check both together.
class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});
  @override
  ConsumerState<EarningsScreen> createState() => _S();
}

class _S extends ConsumerState<EarningsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _range = 'day';

  @override
  void initState() { super.initState(); _tabs = TabController(length: 2, vsync: this); }
  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.snow,
        appBar: AppBar(
          title: const Text('Earnings'),
          bottom: TabBar(
            controller: _tabs,
            labelColor: AppColors.charcoal,
            unselectedLabelColor: AppColors.silver,
            indicatorColor: AppColors.black,
            labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            tabs: const [Tab(text: 'Overview'), Tab(text: 'History')]),
        ),
        body: TabBarView(controller: _tabs, children: [_overview(), _history()]),
      );

  Widget _overview() {
    final data = ref.watch(earningsProvider(_range));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(earningsProvider),
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          decoration: BoxDecoration(
              color: AppColors.cloud, borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.all(4),
          child: Row(children: [
            _rangeTab('Daily', 'day'),
            _rangeTab('Weekly', 'week'),
            _rangeTab('Monthly', 'month'),
          ])),
        const SizedBox(height: 20),
        data.when(
          loading: () => const SkeletonStats(),
          error: (e, _) => ErrorView(
              error: e, scrollable: false,
              onRetry: () => ref.invalidate(earningsProvider)),
          data: (e) => Column(children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                  color: AppColors.black, borderRadius: BorderRadius.circular(22)),
              child: Column(children: [
                Text('Total earned · ${_rangeLabel()}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                const SizedBox(height: 8),
                Text(money(e.total, currency: e.currency),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text('${e.deliveries} ${e.deliveries == 1 ? "delivery" : "deliveries"} completed',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ])),
            const SizedBox(height: 18),
            if (e.series.isNotEmpty)
              PelekaCard(
                padding: const EdgeInsets.fromLTRB(14, 20, 18, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 6, bottom: 14),
                    child: Text('Earnings trend', style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.charcoal))),
                  SizedBox(height: 170, child: _chart(e)),
                ]))
            else
              const QuietEmpty(
                icon: Icons.bar_chart_outlined,
                title: 'No earnings yet',
                message: 'Complete your first delivery to start earning.'),
            const SizedBox(height: 14),
            PelekaCard(
              color: AppColors.cloud,
              child: Row(children: const [
                Icon(Icons.info_outline, size: 17, color: AppColors.ash),
                SizedBox(width: 11),
                Expanded(child: Text(
                    'Earnings are paid out by Peleka dispatch. Contact your '
                    'dispatcher about payout schedules.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.graphite, height: 1.4))),
              ])),
          ]),
        ),
      ]));
  }

  Widget _chart(EarningsSummary e) {
    final pts = e.series.length > 14 ? e.series.sublist(e.series.length - 14) : e.series;
    final maxY = pts.fold<double>(0, (m, p) => p.earnings > m ? p.earnings : m);
    return BarChart(BarChartData(
      alignment: BarChartAlignment.spaceAround,
      maxY: maxY == 0 ? 10 : maxY * 1.25,
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          getTooltipItem: (g, _, rod, __) => BarTooltipItem(
              money(rod.toY, currency: e.currency),
              const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)))),
      titlesData: FlTitlesData(
        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(sideTitles: SideTitles(
          showTitles: true, reservedSize: 26,
          getTitlesWidget: (v, _) {
            final i = v.toInt();
            if (i < 0 || i >= pts.length) return const SizedBox.shrink();
            final b = pts[i].bucket;
            final label = b.length >= 10 ? b.substring(5, 10) : b;
            return Padding(padding: const EdgeInsets.only(top: 6),
                child: Text(label, style: const TextStyle(fontSize: 8.5, color: AppColors.ash)));
          }))),
      gridData: FlGridData(show: true, drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.cloud, strokeWidth: 1)),
      borderData: FlBorderData(show: false),
      barGroups: List.generate(pts.length, (i) => BarChartGroupData(x: i, barRods: [
        BarChartRodData(
          toY: pts[i].earnings,
          width: 13,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
          color: AppColors.black),
      ]))));
  }

  Widget _history() {
    final jobs = ref.watch(historyProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(historyProvider),
      child: jobs.when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(historyProvider)),
        data: (list) {
          if (list.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 60),
              QuietEmpty(
                icon: Icons.history,
                title: 'No completed deliveries yet',
                message: 'Your finished jobs will appear here.'),
            ]);
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final s = list[i];
              return PelekaCard(
                onTap: () => context.push('/job/${s.id}'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(s.trackingNumber, style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.charcoal))),
                    StatusBadge(s.status),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    const Icon(Icons.trip_origin, size: 12, color: AppColors.ash),
                    const SizedBox(width: 6),
                    Expanded(child: Text(s.pickupAddress,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.graphite))),
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    const Icon(Icons.location_on, size: 12, color: AppColors.charcoal),
                    const SizedBox(width: 6),
                    Expanded(child: Text(s.deliveryAddress,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.graphite))),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Text(dateTime(s.createdAt),
                        style: const TextStyle(fontSize: 11, color: AppColors.ash)),
                    const Spacer(),
                    Text(money(s.riderEarnings, currency: s.currency),
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.success)),
                  ]),
                ]));
            });
        }));
  }

  Widget _rangeTab(String label, String value) {
    final sel = _range == value;
    return Expanded(child: GestureDetector(
      onTap: () => setState(() => _range = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: sel
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 4, offset: const Offset(0, 1))]
              : null),
        child: Text(label, style: TextStyle(
            fontSize: 12.5, fontWeight: FontWeight.w700,
            color: sel ? AppColors.charcoal : AppColors.ash)))));
  }

  String _rangeLabel() => switch (_range) {
        'week' => 'this week',
        'month' => 'this month',
        _ => 'today',
      };
}
