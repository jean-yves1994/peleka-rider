import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/location_service.dart';
import '../../../core/constants/kigali.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/format.dart';
import '../../../core/widgets/peleka_button.dart';
import '../../../core/widgets/peleka_card.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/job_repository.dart';
import '../domain/job.dart';
import 'job_map.dart';

/// The screen a rider lives in while working a delivery:
/// map + one clear next action + call buttons + proof capture.
class ActiveJobScreen extends ConsumerStatefulWidget {
  final String id;
  const ActiveJobScreen({super.key, required this.id});
  @override
  ConsumerState<ActiveJobScreen> createState() => _S();
}

class _S extends ConsumerState<ActiveJobScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Tell the location service this is the live job so customer-facing
    // tracking pings start flowing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(locationServiceProvider).setActiveShipment(widget.id);
    });
  }

  @override
  void dispose() {
    ref.read(locationServiceProvider).setActiveShipment(null);
    super.dispose();
  }

  // ── Calling ──────────────────────────────────────────────────────
  Future<void> _call(String phone, String who) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: cleaned),
          mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('dialer unavailable');
    } catch (_) {
      // Fall back to copying so the rider is never stuck.
      await Clipboard.setData(ClipboardData(text: cleaned));
      if (mounted) context.showMessage("Couldn't open dialer — $who's number copied");
    }
  }

  // ── Navigation hand-off ──────────────────────────────────────────
  Future<void> _navigate(double lat, double lng, String label) async {
    // geo: lets the rider use whichever maps app they trust, rather than
    // forcing Google Maps.
    final geo = Uri.parse('geo:$lat,$lng?q=$lat,$lng($label)');
    final gmaps = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
    try {
      if (await canLaunchUrl(geo)) {
        await launchUrl(geo, mode: LaunchMode.externalApplication);
        return;
      }
      await launchUrl(gmaps, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) context.showMessage('No navigation app found');
    }
  }

  // ── Status progression (with proof enforcement) ──────────────────
  Future<void> _advance(Shipment s) async {
    final next = RiderFlow.next(s.status);
    if (next == null) return;

    final proofKind = RiderFlow.requiredProofFor(next);
    File? photo;

    if (proofKind != null) {
      photo = await _capturePhoto(next == RiderFlow.delivered
          ? 'Photo of the delivered parcel'
          : 'Photo of the parcel at pickup');
      if (photo == null) return; // rider backed out
    }

    setState(() => _busy = true);
    try {
      final pos = await ref.read(locationServiceProvider).currentPosition();
      final repo = ref.read(jobRepositoryProvider);

      // Proof must land BEFORE the status change or the backend rejects it.
      if (proofKind != null && photo != null) {
        await repo.uploadProof(
          shipmentId: s.id, kind: proofKind, file: photo,
          lat: pos?.latitude, lng: pos?.longitude,
        );
      }

      await repo.updateStatus(s.id, next, lat: pos?.latitude, lng: pos?.longitude);

      ref.invalidate(jobDetailProvider(widget.id));
      ref.invalidate(activeJobsProvider);

      if (!mounted) return;
      if (next == RiderFlow.delivered) {
        ref.read(locationServiceProvider).setActiveShipment(null);
        _showDeliveredSheet(s);
      } else {
        context.showMessage('Updated to ${titleCase(next)}');
      }
    } catch (e) {
      if (mounted) context.showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<File?> _capturePhoto(String prompt) async {
    final choice = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 40, height: 4,
                decoration: BoxDecoration(
                    color: AppColors.mist, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 18),
            Text(prompt, textAlign: TextAlign.center, style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
            const SizedBox(height: 6),
            const Text('This is required before the status can change.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.ash)),
            const SizedBox(height: 18),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: AppColors.charcoal),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera)),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: AppColors.graphite),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
            const SizedBox(height: 6),
          ]),
        ),
      ),
    );
    if (choice == null) return null;

    try {
      final picked = await ImagePicker().pickImage(
        source: choice,
        imageQuality: 60,
        maxWidth: 1280,
        maxHeight: 1280, // maxWidth alone leaves a portrait photo unbounded
      );
      if (picked == null) return null;

      // The backend runs as a Vercel serverless function, so the request body
      // is capped at 4.5 MB. Fail here — with a retry — rather than letting the
      // rider discover it as a 400 while standing at a doorstep.
      final file = File(picked.path);
      final bytes = await file.length();
      if (bytes > 4 * 1024 * 1024) {
        if (mounted) {
          context.showMessage(
            'That photo is ${(bytes / 1024 / 1024).toStringAsFixed(1)} MB — too large. '
            'Please retake it.');
        }
        return null;
      }
      return file;
    } catch (_) {
      if (mounted) context.showMessage('Camera unavailable');
      return null;
    }
  }

  void _showDeliveredSheet(Shipment s) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 82, height: 82,
              decoration: BoxDecoration(
                  color: AppColors.successBg, shape: BoxShape.circle),
              child: const Icon(Icons.check_circle, color: AppColors.success, size: 44)),
            const SizedBox(height: 18),
            const Text('Delivery complete', style: TextStyle(
                fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.charcoal)),
            const SizedBox(height: 8),
            Text('${money(s.riderEarnings, currency: s.currency)} added to your earnings.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: AppColors.ash)),
            const SizedBox(height: 24),
            PelekaButton(label: 'Back to dashboard', onPressed: () {
              Navigator.pop(ctx);
              context.go('/home');
            }),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(jobDetailProvider(widget.id));

    return Scaffold(
      backgroundColor: AppColors.snow,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home')),
        title: const Text('Active delivery'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(jobDetailProvider(widget.id))),
        ],
      ),
      body: job.when(
        loading: () => const SkeletonList(count: 3),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(jobDetailProvider(widget.id))),
        data: (s) => _body(s),
      ),
      bottomSheet: job.maybeWhen(
        data: (s) => _actionBar(s),
        orElse: () => const SizedBox.shrink(),
      ),
    );
  }

  Widget _body(Shipment s) {
    final pickup = LatLng(s.pickupLat, s.pickupLng);
    final delivery = LatLng(s.deliveryLat, s.deliveryLng);
    // Before pickup the rider heads to the sender; after, to the recipient.
    final headingToPickup =
        s.status == RiderFlow.assigned || s.status == RiderFlow.enRoute;

    return Column(children: [
      SizedBox(
        height: 230,
        child: JobMap(
          pickup: pickup,
          delivery: delivery,
          headingToPickup: headingToPickup,
          onNavigate: () => headingToPickup
              ? _navigate(s.pickupLat, s.pickupLng, s.pickupAddress)
              : _navigate(s.deliveryLat, s.deliveryLng, s.deliveryAddress),
        ),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 130),
          children: [
            Row(children: [
              Expanded(child: Text(s.trackingNumber, style: const TextStyle(
                  fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.charcoal))),
              StatusBadge(s.status),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              const Icon(Icons.route, size: 14, color: AppColors.ash),
              const SizedBox(width: 5),
              Text('${s.distanceKm.toStringAsFixed(1)} km',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.ash)),
              const SizedBox(width: 14),
              const Icon(Icons.payments_outlined, size: 14, color: AppColors.success),
              const SizedBox(width: 5),
              Text('${money(s.riderEarnings, currency: s.currency)} for you',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.success)),
            ]),
            const SizedBox(height: 18),

            PelekaCard(child: _Progress(status: s.status)),
            const SizedBox(height: 14),

            _PartyCard(
              icon: Icons.trip_origin,
              heading: 'PICKUP',
              name: s.senderName,
              address: s.pickupAddress,
              city: s.pickupCity,
              notes: s.pickupNotes,
              highlighted: headingToPickup,
              onCall: () => _call(s.senderPhone, 'Sender'),
              onNavigate: () => _navigate(s.pickupLat, s.pickupLng, s.pickupAddress),
            ),
            const SizedBox(height: 12),
            _PartyCard(
              icon: Icons.location_on,
              heading: 'DELIVERY',
              name: s.recipientName,
              address: s.deliveryAddress,
              city: s.deliveryCity,
              notes: s.deliveryNotes,
              highlighted: !headingToPickup,
              onCall: () => _call(s.recipientPhone, 'Recipient'),
              onNavigate: () => _navigate(s.deliveryLat, s.deliveryLng, s.deliveryAddress),
            ),
            const SizedBox(height: 12),

            PelekaCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('PARCEL', style: TextStyle(
                    fontSize: 10.5, fontWeight: FontWeight.w800,
                    color: AppColors.ash, letterSpacing: 1)),
                const SizedBox(height: 8),
                Text(s.parcelDescription,
                    style: const TextStyle(fontSize: 13.5, color: AppColors.graphite)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  _chip('${s.parcelWeightKg.toStringAsFixed(1)} kg'),
                  if (s.parcelCategory != null) _chip(titleCase(s.parcelCategory!)),
                  if (s.isFragile) _chip('Fragile', tone: AppColors.warning),
                  if (s.requiresSignature) _chip('Signature required'),
                ]),
              ]),
            ),
          ],
        ),
      ),
    ]);
  }

  /// The one action that matters, always reachable.
  Widget _actionBar(Shipment s) {
    final label = RiderFlow.nextLabel(s.status);
    if (label == null) return const SizedBox.shrink();

    final nextStatus = RiderFlow.next(s.status);
    final needsPhoto =
        nextStatus != null && RiderFlow.requiredProofFor(nextStatus) != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
      decoration: BoxDecoration(color: Colors.white, boxShadow: [
        BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -3)),
      ]),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (needsPhoto)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.photo_camera_outlined, size: 13, color: AppColors.ash),
                SizedBox(width: 5),
                Text('A photo is required for this step',
                    style: TextStyle(fontSize: 11.5, color: AppColors.ash)),
              ]),
            ),
          PelekaButton(
            label: label,
            icon: needsPhoto ? Icons.photo_camera : Icons.arrow_forward,
            loading: _busy,
            onPressed: () => _advance(s),
          ),
        ]),
      ),
    );
  }

  Widget _chip(String label, {Color? tone}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: (tone ?? AppColors.charcoal).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label, style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w600, color: tone ?? AppColors.charcoal)),
      );
}

/// Pickup / delivery card with call + navigate — the two actions a rider
/// reaches for most, kept as large tap targets.
class _PartyCard extends StatelessWidget {
  final IconData icon;
  final String heading;
  final String name;
  final String address;
  final String? city;
  final String? notes;
  final bool highlighted;
  final VoidCallback onCall;
  final VoidCallback onNavigate;

  const _PartyCard({
    required this.icon, required this.heading, required this.name,
    required this.address, this.city, this.notes,
    required this.highlighted, required this.onCall, required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: highlighted ? AppColors.black : AppColors.cloud,
              width: highlighted ? 1.6 : 1),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                  color: AppColors.cloud, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 16, color: AppColors.charcoal)),
            const SizedBox(width: 10),
            Text(heading, style: const TextStyle(
                fontSize: 10.5, fontWeight: FontWeight.w800,
                color: AppColors.ash, letterSpacing: 1)),
            const Spacer(),
            if (highlighted)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: AppColors.black, borderRadius: BorderRadius.circular(999)),
                child: const Text('NEXT STOP', style: TextStyle(
                    fontSize: 9, fontWeight: FontWeight.w800,
                    color: Colors.white, letterSpacing: 0.5))),
          ]),
          const SizedBox(height: 12),
          Text(name, style: const TextStyle(
              fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
          const SizedBox(height: 3),
          Text(address, style: const TextStyle(fontSize: 12.5, color: AppColors.graphite)),
          if (city != null)
            Text(city!, style: const TextStyle(fontSize: 11.5, color: AppColors.ash)),
          if (notes != null && notes!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: AppColors.cloud, borderRadius: BorderRadius.circular(11)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.sticky_note_2_outlined, size: 13, color: AppColors.ash),
                const SizedBox(width: 7),
                Expanded(child: Text(notes!, style: const TextStyle(
                    fontSize: 11.5, color: AppColors.graphite, height: 1.35))),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.phone, size: 16),
                label: const Text('Call'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.success,
                  side: const BorderSide(color: Color(0xFFBBE5C8)),
                  padding: const EdgeInsets.symmetric(vertical: 12)),
                onPressed: onCall),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.navigation_outlined, size: 16),
                label: const Text('Navigate'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12)),
                onPressed: onNavigate),
            ),
          ]),
        ]),
      );
}

/// Horizontal progress rail showing where the rider is in the flow.
class _Progress extends StatelessWidget {
  final String status;
  const _Progress({required this.status});

  static const List<(String, String, IconData)> _steps = [
    (RiderFlow.assigned, 'Assigned', Icons.assignment_outlined),
    (RiderFlow.enRoute, 'To pickup', Icons.two_wheeler),
    (RiderFlow.pickedUp, 'Picked up', Icons.inventory_2_outlined),
    (RiderFlow.inTransit, 'In transit', Icons.local_shipping_outlined),
    (RiderFlow.outForDelivery, 'Delivering', Icons.near_me_outlined),
    (RiderFlow.delivered, 'Delivered', Icons.check_circle_outline),
  ];

  @override
  Widget build(BuildContext context) {
    final currentIdx = _steps.indexWhere((s) => s.$1 == status);
    return Row(children: List.generate(_steps.length, (i) {
      final done = currentIdx >= 0 && i <= currentIdx;
      final isCurrent = i == currentIdx;
      return Expanded(
        child: Column(children: [
          Row(children: [
            Expanded(child: Container(
              height: 2,
              color: i == 0 ? Colors.transparent : (done ? AppColors.black : AppColors.mist))),
            Container(
              width: isCurrent ? 26 : 20,
              height: isCurrent ? 26 : 20,
              decoration: BoxDecoration(
                color: done ? AppColors.black : AppColors.cloud,
                shape: BoxShape.circle,
                border: isCurrent
                    ? Border.all(color: AppColors.mist, width: 3)
                    : null),
              child: Icon(_steps[i].$3,
                  size: isCurrent ? 13 : 10,
                  color: done ? Colors.white : AppColors.silver)),
            Expanded(child: Container(
              height: 2,
              color: i == _steps.length - 1
                  ? Colors.transparent
                  : (currentIdx > i ? AppColors.black : AppColors.mist))),
          ]),
          const SizedBox(height: 5),
          Text(_steps[i].$2, textAlign: TextAlign.center, style: TextStyle(
              fontSize: 8.5,
              fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
              color: done ? AppColors.charcoal : AppColors.silver)),
        ]),
      );
    }));
  }
}
