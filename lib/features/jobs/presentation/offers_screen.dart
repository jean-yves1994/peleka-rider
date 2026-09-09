import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/format.dart';
import '../../../core/widgets/peleka_button.dart';
import '../../../core/widgets/peleka_card.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/job_repository.dart';
import '../domain/job.dart';

/// Job offers. Each expires ~15 minutes after dispatch assigns it, so the
/// countdown is front-and-centre and the list auto-refreshes.
class OffersScreen extends ConsumerStatefulWidget {
  const OffersScreen({super.key});
  @override
  ConsumerState<OffersScreen> createState() => _S();
}

class _S extends ConsumerState<OffersScreen> {
  Timer? _tick;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    // Repaint every second so countdowns stay live; refetch every 20s.
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(() {});
      if (t.tick % 20 == 0) ref.invalidate(offersProvider);
    });
  }

  @override
  void dispose() { _tick?.cancel(); super.dispose(); }

  Future<void> _accept(Assignment a) async {
    setState(() => _busyId = a.id);
    try {
      await ref.read(jobRepositoryProvider).accept(a.id);
      ref.invalidate(offersProvider);
      ref.invalidate(activeJobsProvider);
      if (!mounted) return;
      context.showMessage('Job accepted — head to pickup');
      context.push('/job/${a.shipmentId}');
    } catch (e) {
      if (mounted) context.showError(e);
      ref.invalidate(offersProvider); // it may have gone to another rider
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reject(Assignment a) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (d) {
        final c = TextEditingController();
        return AlertDialog(
          title: const Text('Decline this job?'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('It will be offered to another rider. Let dispatch know why (optional):',
                style: TextStyle(fontSize: 13, color: AppColors.ash)),
            const SizedBox(height: 12),
            TextField(controller: c, autofocus: true,
                decoration: const InputDecoration(hintText: 'e.g. too far from me')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Keep it')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.pop(d, c.text.trim().isEmpty ? 'Declined' : c.text.trim()),
              child: const Text('Decline')),
          ]);
      });
    if (reason == null) return;

    setState(() => _busyId = a.id);
    try {
      await ref.read(jobRepositoryProvider).reject(a.id, reason: reason);
      ref.invalidate(offersProvider);
      if (mounted) context.showMessage('Job declined');
    } catch (e) {
      if (mounted) context.showError(e);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(openShipmentsProvider);
    final offers = ref.watch(offersProvider);

    return Scaffold(
      backgroundColor: AppColors.snow,
      appBar: AppBar(
        title: const Text('Deliveries'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(openShipmentsProvider);
              ref.invalidate(offersProvider);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(openShipmentsProvider);
          ref.invalidate(offersProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
          children: [
            const Text('Available deliveries', style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.charcoal)),
            const SizedBox(height: 5),
            const Text(
              'Claim an unassigned paid delivery or a Premier delivery that is approved for later payment.',
              style: TextStyle(fontSize: 12, color: AppColors.ash),
            ),
            const SizedBox(height: 12),
            open.when(
              loading: () => const SkeletonList(count: 2),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(openShipmentsProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return const QuietEmpty(
                    icon: Icons.local_shipping_outlined,
                    title: 'No available deliveries',
                    message: 'Paid and Premier deliveries will appear here when they are ready.',
                  );
                }
                return Column(
                  children: list.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _OpenShipmentCard(
                      item: item,
                      busy: _busyId == 'open:${item.shipment.id}',
                      onClaim: () => _claim(item),
                    ),
                  )).toList(),
                );
              },
            ),
            const SizedBox(height: 18),
            const Text('Dispatch offers', style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.charcoal)),
            const SizedBox(height: 5),
            const Text(
              'Jobs directly offered to you by dispatch.',
              style: TextStyle(fontSize: 12, color: AppColors.ash),
            ),
            const SizedBox(height: 12),
            offers.when(
              loading: () => const SkeletonList(count: 2),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(offersProvider),
              ),
              data: (list) {
                final live = list.where((o) => !o.isExpired).toList();
                if (live.isEmpty) {
                  return const QuietEmpty(
                    icon: Icons.inbox_outlined,
                    title: 'No dispatch offers',
                    message: 'Dispatch offers will appear here when a job is assigned to you.',
                  );
                }
                return Column(
                  children: live.map((a) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _OfferCard(
                      assignment: a,
                      busy: _busyId == a.id,
                      onAccept: () => _accept(a),
                      onReject: () => _reject(a),
                    ),
                  )).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _claim(OpenShipment item) async {
    final id = item.shipment.id;
    setState(() => _busyId = 'open:$id');
    try {
      await ref.read(jobRepositoryProvider).claim(id);
      ref.invalidate(openShipmentsProvider);
      ref.invalidate(activeJobsProvider);
      if (!mounted) return;
      context.showMessage(
        item.isPremierCustomer
            ? 'Premier delivery claimed — payment will be settled later'
            : 'Delivery claimed — head to pickup',
      );
      context.push('/job/$id');
    } catch (e) {
      if (mounted) context.showError(e);
      ref.invalidate(openShipmentsProvider);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }
}

class _OpenShipmentCard extends StatelessWidget {
  final OpenShipment item;
  final bool busy;
  final VoidCallback onClaim;

  const _OpenShipmentCard({
    required this.item,
    required this.busy,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final s = item.shipment;
    final premier = item.isPremierCustomer;

    return PelekaCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: premier ? AppColors.warning.withValues(alpha: 0.10) : AppColors.cloud,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(children: [
            Icon(
              premier ? Icons.workspace_premium_outlined : Icons.check_circle_outline,
              size: 16,
              color: premier ? AppColors.warning : AppColors.success,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                premier ? 'PREMIER • PAYMENT DUE LATER' : 'PAID • READY TO CLAIM',
                style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w800,
                  color: premier ? AppColors.warning : AppColors.success,
                ),
              ),
            ),
            Text('${s.distanceKm.toStringAsFixed(1)} km',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                color: AppColors.graphite)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(s.trackingNumber,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                  color: AppColors.charcoal))),
              Text(money(s.riderEarnings, currency: s.currency),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900,
                  color: AppColors.success)),
            ]),
            const Align(
              alignment: Alignment.centerRight,
              child: Text('you earn',
                style: TextStyle(fontSize: 10.5, color: AppColors.ash)),
            ),
            const SizedBox(height: 14),
            _leg(Icons.trip_origin, 'Pickup', s.pickupAddress, s.pickupCity),
            Container(margin: const EdgeInsets.only(left: 15),
              width: 1, height: 18, color: AppColors.mist),
            _leg(Icons.location_on, 'Delivery', s.deliveryAddress, s.deliveryCity),
            const SizedBox(height: 14),
            if (premier)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'This Premier customer is allowed to pay after delivery. '
                  'You can claim the shipment normally.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.graphite, height: 1.4),
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: PelekaButton(
                label: 'Claim delivery',
                icon: Icons.check_circle_outline,
                loading: busy,
                onPressed: busy ? null : onClaim,
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _leg(IconData icon, String label, String address, String? city) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 31, height: 31,
          decoration: BoxDecoration(
            color: AppColors.cloud,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 15, color: AppColors.charcoal),
        ),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.ash)),
          Text(address, style: const TextStyle(fontSize: 13,
            fontWeight: FontWeight.w600, color: AppColors.charcoal)),
          if (city != null)
            Text(city, style: const TextStyle(fontSize: 11, color: AppColors.ash)),
        ])),
      ]);
}

class _OfferCard extends StatelessWidget {
  final Assignment assignment;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _OfferCard({
    required this.assignment, required this.busy,
    required this.onAccept, required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final s = assignment.shipment;
    final left = assignment.expiresAt?.difference(DateTime.now()).inSeconds ?? 0;
    final urgent = left > 0 && left < 300; // under 5 min

    return PelekaCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        // Countdown strip — the thing that decides whether they act now
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: urgent ? AppColors.errorBg : AppColors.cloud,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
          child: Row(children: [
            Icon(Icons.timer_outlined, size: 15,
                color: urgent ? AppColors.error : AppColors.charcoal),
            const SizedBox(width: 7),
            Text('Expires in ${countdown(assignment.expiresAt)}',
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w800,
                    color: urgent ? AppColors.error : AppColors.charcoal)),
            const Spacer(),
            if (s != null)
              Text('${s.distanceKm.toStringAsFixed(1)} km',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.graphite)),
          ])),

        Padding(padding: const EdgeInsets.all(18), child: Column(children: [
          if (s != null) ...[
            Row(children: [
              Expanded(child: Text(s.trackingNumber, style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.charcoal))),
              Text(money(s.riderEarnings, currency: s.currency),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.success)),
            ]),
            const Align(alignment: Alignment.centerRight,
                child: Text('you earn', style: TextStyle(fontSize: 10.5, color: AppColors.ash))),
            const SizedBox(height: 14),

            _leg(Icons.trip_origin, 'Pickup', s.pickupAddress, s.pickupCity),
            Container(margin: const EdgeInsets.only(left: 15),
                width: 1, height: 18, color: AppColors.mist),
            _leg(Icons.location_on, 'Delivery', s.deliveryAddress, s.deliveryCity),

            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (s.parcelCategory != null)
                _chip(titleCase(s.parcelCategory!), Icons.category_outlined),
              if (s.isFragile)
                _chip('Fragile', Icons.warning_amber_rounded, tone: AppColors.warning),
              if (s.requiresSignature) _chip('Signature', Icons.draw_outlined),
            ]),
            if (s.parcelDescription.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                    color: AppColors.cloud, borderRadius: BorderRadius.circular(12)),
                child: Text(s.parcelDescription,
                    style: const TextStyle(fontSize: 12, color: AppColors.graphite))),
            ],
          ] else
            const Text('Offer details unavailable',
                style: TextStyle(fontSize: 13, color: AppColors.ash)),

          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: PelekaButton(
                label: 'Decline', outlined: true, onPressed: busy ? null : onReject)),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: PelekaButton(
                label: 'Accept job', icon: Icons.check, loading: busy, onPressed: onAccept)),
          ]),
        ])),
      ]));
  }

  Widget _leg(IconData i, String label, String addr, String? city) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 31, height: 31,
          decoration: BoxDecoration(
              color: AppColors.cloud, borderRadius: BorderRadius.circular(10)),
          child: Icon(i, size: 15, color: AppColors.charcoal)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.ash)),
          Text(addr, style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.charcoal)),
          if (city != null)
            Text(city, style: const TextStyle(fontSize: 11, color: AppColors.ash)),
        ])),
      ]);

  Widget _chip(String label, IconData icon, {Color? tone}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: (tone ?? AppColors.charcoal).withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 11, color: tone ?? AppColors.charcoal),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: tone ?? AppColors.charcoal)),
        ]));
}
