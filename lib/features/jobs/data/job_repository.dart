import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http_parser/http_parser.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/app_exception.dart';
import '../../auth/presentation/auth_view_model.dart';
import '../domain/job.dart';

class JobRepository {
  final ApiClient _api;
  JobRepository(this._api);

  Future<List<Assignment>> offers() async {
    final res = await _api.get('/api/rider/assignments', query: {'status': 'offered'});
    final list = res['data'];
    if (list is! List) return [];
    return list.map((e) => Assignment.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> accept(String assignmentId) async =>
      _api.post('/api/rider/assignments/$assignmentId/accept', body: {});

  /// Shipments that are unassigned and ready for a rider to claim.
  /// Standard shipments must already be paid; Premier/contract shipments
  /// may be claimed before payment.
  Future<List<OpenShipment>> openShipments({int limit = 30}) async {
    final res = await _api.get('/api/rider/open-shipments', query: {'limit': limit});
    final list = res['data'];
    if (list is! List) return [];
    return list
        .map((e) => OpenShipment.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Claim an available shipment. The backend performs an atomic conditional
  /// update so only one rider can win if multiple riders tap at once.
  Future<void> claim(String shipmentId) async {
    await _api.post('/api/rider/shipments/$shipmentId/accept', body: {});
  }

  Future<void> reject(String assignmentId, {String? reason}) async =>
      _api.post('/api/rider/assignments/$assignmentId/reject',
          body: {if (reason != null) 'reason': reason});

  Future<List<Shipment>> activeJobs() async {
    final res = await _api.get('/api/rider/jobs');
    final list = res['data'];
    if (list is! List) return [];
    return list.map((e) => Shipment.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<Shipment> detail(String id) async {
    final res = await _api.get('/api/shipments/$id');
    final data = res['data'];
    final raw = data is Map && data['shipment'] != null ? data['shipment'] : data;
    return Shipment.fromJson(Map<String, dynamic>.from(raw));
  }

  /// Completed / closed deliveries, newest first.
  Future<List<Shipment>> history({int page = 1, int pageSize = 50}) async {
    final res = await _api.get('/api/shipments', query: {
      'page': page, 'pageSize': pageSize, 'sort': 'created_at', 'order': 'desc',
    });
    final list = res['data'];
    if (list is! List) return [];
    const closed = {'delivered', 'cancelled', 'returned', 'failed_delivery', 'failed_pickup'};
    return list
        .map((e) => Shipment.fromJson(Map<String, dynamic>.from(e)))
        .where((s) => closed.contains(s.status))
        .toList();
  }

  Future<void> updateStatus(String shipmentId, String status,
      {double? lat, double? lng, String? note}) async {
    await _api.patch('/api/shipments/$shipmentId/status', body: {
      'status': status,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (note != null) 'note': note,
    });
  }

  /// Upload a proof photo, then attach it to the shipment.
  /// The backend requires the proof to exist BEFORE the matching status change.
  Future<void> uploadProof({
    required String shipmentId,
    required String kind,
    required File file,
    double? lat,
    double? lng,
  }) async {
    final name = file.path.split(Platform.pathSeparator).last;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    final form = FormData.fromMap({
      'purpose': 'proof',
      'file': await MultipartFile.fromFile(file.path, filename: name,
          contentType: MediaType('image', ext == 'png' ? 'png' : 'jpeg')),
    });

    final up = await _api.postForm('/api/uploads', form);
    final url = (up['data']?['url'] ?? up['data']?['file_url'])?.toString();
    if (url == null || url.isEmpty) {
      throw const AppException(
        message: 'Photo upload failed',
        hint: 'Please try taking the photo again.',
        kind: AppErrorKind.server,
      );
    }

    await _api.post('/api/shipments/$shipmentId/proofs', body: {
      'kind': kind,
      'file_url': url,
      'mime_type': up['data']?['mime_type'] ?? 'image/jpeg',
      'file_size': up['data']?['file_size'],
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
    });
  }

  Future<void> setStatus(String status) async =>
      _api.patch('/api/rider/status', body: {'status': status});
}

final jobRepositoryProvider =
    Provider<JobRepository>((ref) => JobRepository(ref.watch(apiClientProvider)));

// ─────────────────────────────────────────────────────────────────────
// Auth-guarded providers.
//
// Each short-circuits when signed out. Without this, every list keeps
// polling after logout, fires a tokenless request, and surfaces
// "401 Missing Bearer token" — which is what left the app stuck.
// ─────────────────────────────────────────────────────────────────────

final offersProvider = FutureProvider.autoDispose<List<Assignment>>((ref) async {
  if (!ref.watch(isAuthenticatedProvider)) return [];
  return ref.watch(jobRepositoryProvider).offers();
});

final openShipmentsProvider =
    FutureProvider.autoDispose<List<OpenShipment>>((ref) async {
  if (!ref.watch(isAuthenticatedProvider)) return [];
  return ref.watch(jobRepositoryProvider).openShipments();
});

final activeJobsProvider = FutureProvider.autoDispose<List<Shipment>>((ref) async {
  if (!ref.watch(isAuthenticatedProvider)) return [];
  return ref.watch(jobRepositoryProvider).activeJobs();
});

final historyProvider = FutureProvider.autoDispose<List<Shipment>>((ref) async {
  if (!ref.watch(isAuthenticatedProvider)) return [];
  return ref.watch(jobRepositoryProvider).history();
});

final jobDetailProvider =
    FutureProvider.autoDispose.family<Shipment, String>((ref, id) async {
  if (!ref.watch(isAuthenticatedProvider)) {
    throw const AppException(
      message: 'Your session has ended',
      hint: 'Please sign in again.',
      kind: AppErrorKind.unauthorised,
    );
  }
  return ref.watch(jobRepositoryProvider).detail(id);
});
