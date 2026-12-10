import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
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
  final ImagePicker _picker = ImagePicker();
  XFile? _recoveredPhoto;
  bool _recoveringLostPhoto = false;

  @override
  void initState() {
    super.initState();
    // Listen once when the screen is created. Riverpod 2.x supports
    // fireImmediately on listenManual (not on ref.listen in build).
    ref.listenManual<AsyncValue<Shipment>>(
      jobDetailProvider(widget.id),
      (previous, next) {
        next.whenData((shipment) {
          if (shipment.status == 'delivered') {
            ref.read(locationServiceProvider).setActiveShipment(null);
          } else {
            ref.read(locationServiceProvider).setActiveShipment(widget.id);
            if (previous?.valueOrNull == null) _recoverLostCameraResult();
          }
        });
      },
      fireImmediately: true,
    );
  }

  /// Android may destroy the activity while the external camera is open.
  /// Recover the captured image when Flutter recreates the app.
  Future<void> _recoverLostCameraResult() async {
    if (_recoveringLostPhoto) return;
    _recoveringLostPhoto = true;
    try {
      final response = await _picker.retrieveLostData();
      if (response.isEmpty) return;
      if (response.files != null && response.files!.isNotEmpty) {
        _recoveredPhoto = response.files!.first;
        if (mounted) {
          context.showMessage(
            'Your previous camera photo was recovered. Tap the confirmation button to attach it.',
          );
        }
      } else if (response.exception != null && mounted) {
        context.showMessage('The previous camera capture could not be recovered. Please take the photo again.');
      }
    } catch (_) {
      // Recovery is best-effort; normal capture remains available.
    } finally {
      _recoveringLostPhoto = false;
    }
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
    // Use Google's universal directions URL. Android opens the Google Maps
    // app when installed and otherwise falls back to the browser.
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '$lat,$lng',
      'destination_place_id': '',
      'travelmode': 'driving',
      'dir_action': 'navigate',
    });
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        context.showMessage('Unable to open Google Maps. Check your connection and try again.');
      }
    } catch (_) {
      if (mounted) context.showMessage('Unable to open Google Maps. Please try again.');
    }
  }

  // ── Status progression (with proof enforcement) ──────────────────
  Future<void> _advance(Shipment s) async {
    if (_busy) return;
    final next = RiderFlow.next(s.status);
    if (next == null) return;

    // Fail closed: delivery cannot start until the backend-confirmed status
    // has advanced beyond pickup. This also protects against stale UI taps.
    final hasPickedUp = {
      RiderFlow.pickedUp,
      RiderFlow.inTransit,
      RiderFlow.outForDelivery,
    }.contains(s.status);
    if (next == RiderFlow.delivered && !hasPickedUp) return;

    setState(() => _busy = true);
    try {
      final proofKind = RiderFlow.requiredProofFor(next);
      File? photo;

      if (proofKind != null) {
        photo = await _capturePhoto();
        if (photo == null) {
          if (mounted) {
            context.showMessage('A live camera photo is required to continue.');
          }
          return;
        }
      }

      final requiresGeofence = next == RiderFlow.pickedUp || next == RiderFlow.delivered;
      final pos = await ref.read(locationServiceProvider).currentPosition();
      if (requiresGeofence && pos == null) {
        if (mounted) context.showMessage(
          'We could not get your current location. Turn on GPS, allow precise location for Peleka Rider, and try again.',
        );
        return;
      }
      if (requiresGeofence && pos!.accuracy > 50) {
        if (mounted) context.showMessage(
          'Your GPS signal is not accurate enough (' + pos.accuracy.round().toString() + 'm). Move to an open area and refresh your location.',
        );
        return;
      }
      final repo = ref.read(jobRepositoryProvider);

      // Upload proof first. The backend status transition must never succeed
      // without its corresponding proof record.
      if (proofKind != null && photo != null) {
        await repo.uploadProof(
          shipmentId: s.id,
          kind: proofKind,
          file: photo,
          lat: pos?.latitude,
          lng: pos?.longitude,
          accuracyM: pos?.accuracy,
          locationTimestamp: pos?.timestamp,
        );
      }

      await repo.updateStatus(
        s.id,
        next,
        lat: pos?.latitude,
        lng: pos?.longitude,
        accuracyM: pos?.accuracy,
        locationTimestamp: pos?.timestamp,
      );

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

  Future<File?> _capturePhoto() async {
    // Proof photos must be captured live. Gallery uploads are deliberately
    // excluded so an old image cannot be used as pickup/delivery evidence.
    try {
      final picked = _recoveredPhoto ??
          await _picker.pickImage(
            source: ImageSource.camera,
            imageQuality: 72,
            maxWidth: 1600,
            maxHeight: 1600,
            requestFullMetadata: false,
          );
      _recoveredPhoto = null;
      if (picked == null) return null;

      final source = File(picked.path);
      if (!await source.exists()) {
        throw const FileSystemException('The camera image is no longer available.');
      }

      // Persist the camera result in app-owned temporary storage before any
      // network work. Android's cache-backed picker file may be reclaimed.
      final tempDir = await getTemporaryDirectory();
      final extension = p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path);
      final file = await source.copy(
        p.join(tempDir.path, 'proof_${DateTime.now().microsecondsSinceEpoch}$extension'),
      );

      // Vercel serverless request-body limit is 4.5 MB. Keep a margin for
      // multipart overhead and return a clear retry instruction.
      final bytes = await file.length();
      if (bytes == 0) {
        if (mounted) context.showMessage('The camera returned an empty photo. Please try again.');
        return null;
      }
      if (bytes > 4 * 1024 * 1024) {
        if (mounted) {
          context.showMessage(
            'Photo is ${(bytes / 1024 / 1024).toStringAsFixed(1)} MB. Please retake it closer or with less detail.',
          );
        }
        return null;
      }
      return file;
    } on PlatformException catch (e) {
      if (!mounted) return null;
      final message = switch (e.code) {
        'camera_access_denied' || 'camera_access_denied_without_prompt' =>
          'Camera access is blocked. Enable camera access in Android app settings.',
        'no_available_camera' =>
          'No camera is available on this device.',
        _ => 'Could not open the camera. Please try again.',
      };
      context.showMessage(message);
      return null;
    } on FileSystemException {
      if (mounted) context.showMessage('The photo could not be read. Please take it again.');
      return null;
    } catch (e) {
      if (mounted) context.showMessage('Camera capture failed. Please try again.');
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
        title: Text(ref.watch(jobDetailProvider(widget.id)).valueOrNull?.status == 'delivered' ? 'Delivery details' : 'Active delivery'),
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
    final readOnly = s.status == 'delivered';
    final pickup = LatLng(s.pickupLat, s.pickupLng);
    final delivery = LatLng(s.deliveryLat, s.deliveryLng);
    // Fail closed: only the three backend-confirmed post-pickup states
    // unlock delivery navigation. Unknown/new statuses remain pickup-bound.
    const postPickupStatuses = {
      RiderFlow.pickedUp,
      RiderFlow.inTransit,
      RiderFlow.outForDelivery,
      RiderFlow.delivered,
    };
    final headingToPickup = !postPickupStatuses.contains(s.status);

    return Column(children: [
      SizedBox(
        height: 230,
        child: JobMap(
          pickup: pickup,
          delivery: delivery,
          headingToPickup: headingToPickup,
          readOnly: readOnly,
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
              readOnly: readOnly,
              onCall: () => _call(s.senderPhone, 'Sender'),
              onNavigate: headingToPickup
                  ? () => _navigate(s.pickupLat, s.pickupLng, s.pickupAddress)
                  : null,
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
              readOnly: readOnly,
              onCall: () => _call(s.recipientPhone, 'Recipient'),
              onNavigate: headingToPickup
                  ? null
                  : () => _navigate(s.deliveryLat, s.deliveryLng, s.deliveryAddress),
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
    if (s.status == 'delivered') return const SizedBox.shrink();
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
  final bool readOnly;
  final VoidCallback onCall;
  final VoidCallback? onNavigate;

  const _PartyCard({
    required this.icon, required this.heading, required this.name,
    required this.address, this.city, this.notes,
    required this.highlighted, this.readOnly = false, required this.onCall, required this.onNavigate,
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!readOnly)
              Row(children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                      color: AppColors.cloud,
                      borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, size: 16, color: AppColors.charcoal),
                ),
                const SizedBox(width: 10),
                Text(heading, style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ash,
                    letterSpacing: 1)),
                const Spacer(),
                if (highlighted)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: AppColors.black,
                        borderRadius: BorderRadius.circular(999)),
                    child: const Text('NEXT STOP', style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.5)),
                  ),
              ]),
            const SizedBox(height: 12),
            Text(name, style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.charcoal)),
            const SizedBox(height: 3),
            Text(address, style: const TextStyle(
                fontSize: 12.5, color: AppColors.graphite)),
            if (city != null && city!.trim().isNotEmpty)
              Text(city!, style: const TextStyle(
                  fontSize: 11.5, color: AppColors.ash)),
            if (!readOnly) ...[
              if (notes != null && notes!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: AppColors.cloud,
                      borderRadius: BorderRadius.circular(11)),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.sticky_note_2_outlined,
                            size: 13, color: AppColors.ash),
                        const SizedBox(width: 7),
                        Expanded(child: Text(notes!, style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.graphite,
                            height: 1.35))),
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
                    onPressed: onCall,
                  ),
                ),
                const SizedBox(width: 10),
                if (onNavigate != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.navigation_outlined, size: 16),
                      label: const Text('Navigate'),
                      style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12)),
                      onPressed: onNavigate,
                    ),
                  )
                else
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.cloud,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('Available after pickup',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.ash)),
                    ),
                  ),
              ]),
            ],
          ],
        ),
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
