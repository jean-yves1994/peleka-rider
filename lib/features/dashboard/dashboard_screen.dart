import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/error_view.dart';
import '../../core/widgets/format.dart';
import '../../core/widgets/peleka_card.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/status_badge.dart';
import '../auth/presentation/auth_view_model.dart';
import '../earnings/data/earnings_repository.dart';
import '../jobs/data/job_repository.dart';
import 'online_provider.dart';

/// Rider command centre: duty toggle, today's earnings, current job, offers.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _S();
}

class _S extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(authViewModelProvider.notifier).refresh();
      final u = ref.read(authViewModelProvider).user;
      if (u != null && mounted) {
        ref.read(onlineControllerProvider.notifier).hydrate(u.status);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authViewModelProvider).user;
    final online = ref.watch(onlineControllerProvider);
    final active = ref.watch(activeJobsProvider);
    final offers = ref.watch(offersProvider);
    final openShipments = ref.watch(openShipmentsProvider);
    final today = ref.watch(earningsProvider('day'));

    final first = (user?.fullName ?? '').split(' ').first;

    return Scaffold(
      backgroundColor: AppColors.snow,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(activeJobsProvider);
            ref.invalidate(offersProvider);
            ref.invalidate(openShipmentsProvider);
            ref.invalidate(earningsProvider);
            await ref.read(authViewModelProvider.notifier).refresh();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Muraho${first.isNotEmpty ? ", $first" : ""}',
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.charcoal)),
                    const Text('Ready to ride?',
                        style: TextStyle(fontSize: 13, color: AppColors.ash)),
                  ]),
                ),
                IconButton(
                  icon: const Icon(Icons.notifications_outlined),
                  onPressed: () => context.push('/notifications')),
              ]),
              const SizedBox(height: 16),

              // ── Duty toggle: the single most important control ──
              _DutyCard(
                isOnline: online.isOnline,
                busy: online.busy,
                error: online.error,
                onToggle: () => ref.read(onlineControllerProvider.notifier).toggle(),
              ),
              const SizedBox(height: 16),

              // ── Today's earnings ──
              today.when(
                loading: () => const SkeletonStats(),
                error: (_, __) => const SizedBox.shrink(),
                data: (e) => PelekaCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(children: [
                    const Text('TODAY', style: TextStyle(
                        fontSize: 10.5, fontWeight: FontWeight.w800,
                        color: AppColors.ash, letterSpacing: 1)),
                    const SizedBox(height: 8),
                    Text(money(e.total, currency: e.currency),
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.charcoal)),
                    const SizedBox(height: 4),
                    Text('${e.deliveries} ${e.deliveries == 1 ? "delivery" : "deliveries"}',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.ash)),
                  ]),
                ),
              ),
              const SizedBox(height: 20),

              // ── Current job ──
              const _SectionLabel('Current delivery'),
              const SizedBox(height: 8),
              active.when(
                loading: () => const SkeletonCard(),
                error: (e, _) => ErrorView(
                    error: e, scrollable: false,
                    onRetry: () => ref.invalidate(activeJobsProvider)),
                data: (jobs) {
                  if (jobs.isEmpty) {
                    return const QuietEmpty(
                      icon: Icons.local_shipping_outlined,
                      title: 'No active delivery',
                      message: 'Accepted jobs appear here.',
                    );
                  }
                  final s = jobs.first;
                  return PelekaCard(
                    onTap: () => context.push('/job/${s.id}'),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(s.trackingNumber, style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w800,
                            color: AppColors.charcoal))),
                        StatusBadge(s.status),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        const Icon(Icons.location_on, size: 14, color: AppColors.charcoal),
                        const SizedBox(width: 6),
                        Expanded(child: Text(s.deliveryAddress,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: AppColors.graphite))),
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        Text(money(s.riderEarnings, currency: s.currency),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800,
                                color: AppColors.success)),
                        const Spacer(),
                        const Text('Open', style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700,
                            color: AppColors.charcoal)),
                        const Icon(Icons.chevron_right, size: 18, color: AppColors.charcoal),
                      ]),
                    ]),
                  );
                },
              ),
              const SizedBox(height: 20),

              // ── Available self-assign shipments ──
              Row(children: [
                const Expanded(child: _SectionLabel('Available deliveries')),
                TextButton(
                    onPressed: () => context.go('/offers'),
                    child: const Text('See all')),
              ]),
              const SizedBox(height: 4),
              openShipments.when(
                loading: () => const SkeletonCard(),
                error: (_, __) => const SizedBox.shrink(),
                data: (list) {
                  if (list.isEmpty) {
                    return const QuietEmpty(
                      icon: Icons.local_shipping_outlined,
                      title: 'No available deliveries',
                      message: 'Paid and Premier deliveries appear here when they are ready to claim.',
                    );
                  }
                  return Column(
                    children: list.take(2).map((o) {
                      final s = o.shipment;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: PelekaCard(
                          onTap: () => context.go('/offers'),
                          child: Row(children: [
                            Container(
                              width: 38, height: 38,
                              decoration: BoxDecoration(
                                color: AppColors.cloud,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.local_shipping_outlined,
                                  size: 19, color: AppColors.charcoal),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(s.trackingNumber,
                                    style: const TextStyle(
                                      fontSize: 13.5, fontWeight: FontWeight.w700,
                                      color: AppColors.charcoal)),
                                const SizedBox(height: 3),
                                Text(
                                  '${s.pickupAddress} → ${s.deliveryAddress}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.ash)),
                                if (o.isPremierCustomer)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text('Premier • payment due later',
                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700,
                                        color: AppColors.warning)),
                                  ),
                              ]),
                            ),
                            Text(money(s.riderEarnings, currency: s.currency),
                                style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800,
                                  color: AppColors.success)),
                          ]),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 20),

              // ── Offers preview ──
              Row(children: [
                const Expanded(child: _SectionLabel('New offers')),
                TextButton(
                    onPressed: () => context.go('/offers'),
                    child: const Text('See all')),
              ]),
              const SizedBox(height: 4),
              offers.when(
                loading: () => const SkeletonCard(),
                error: (_, __) => const SizedBox.shrink(),
                data: (list) {
                  final live = list.where((o) => !o.isExpired).toList();
                  if (live.isEmpty) {
                    return QuietEmpty(
                      icon: Icons.inbox_outlined,
                      title: online.isOnline ? 'No offers right now' : 'You are offline',
                      message: online.isOnline
                          ? 'Dispatch sends jobs to available riders nearby.'
                          : 'Go online to start receiving job offers.',
                    );
                  }
                  return Column(
                    children: live.take(2).map((o) {
                      final s = o.shipment;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: PelekaCard(
                          onTap: () => context.go('/offers'),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(s?.trackingNumber ?? 'Job offer',
                                    style: const TextStyle(
                                        fontSize: 13.5, fontWeight: FontWeight.w700,
                                        color: AppColors.charcoal)),
                                const SizedBox(height: 3),
                                Text('Expires in ${countdown(o.expiresAt)}',
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.ash)),
                              ]),
                            ),
                            if (s != null)
                              Text(money(s.riderEarnings, currency: s.currency),
                                  style: const TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w800,
                                      color: AppColors.success)),
                          ]),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(
      fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.charcoal));
}

class _DutyCard extends StatelessWidget {
  final bool isOnline;
  final bool busy;
  final String? error;
  final VoidCallback onToggle;

  const _DutyCard({
    required this.isOnline, required this.busy, this.error, required this.onToggle,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isOnline ? AppColors.black : AppColors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: isOnline ? AppColors.black : AppColors.cloud),
        ),
        child: Column(children: [
          Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: isOnline
                    ? Colors.white.withValues(alpha: 0.15)
                    : AppColors.cloud,
                shape: BoxShape.circle),
              child: Icon(
                isOnline ? Icons.wifi_tethering : Icons.wifi_tethering_off,
                color: isOnline ? Colors.white : AppColors.silver,
                size: 21)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(isOnline ? 'You are online' : 'You are offline',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800,
                        color: isOnline ? Colors.white : AppColors.charcoal)),
                const SizedBox(height: 2),
                Text(
                  isOnline
                      ? 'Receiving job offers from dispatch'
                      : 'Go online to receive job offers',
                  style: TextStyle(
                      fontSize: 12,
                      color: isOnline ? Colors.white70 : AppColors.ash)),
              ]),
            ),
            Switch(
              value: isOnline,
              onChanged: busy ? null : (_) => onToggle(),
              activeThumbColor: Colors.white,
              activeTrackColor: Colors.white.withValues(alpha: 0.35),
            ),
          ]),
          if (error != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                  color: AppColors.errorBg, borderRadius: BorderRadius.circular(12)),
              child: Text(error!, style: const TextStyle(
                  fontSize: 11.5, color: AppColors.error, height: 1.4)),
            ),
          ],
        ]),
      );
}
