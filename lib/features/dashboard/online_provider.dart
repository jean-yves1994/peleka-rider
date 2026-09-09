import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/location_service.dart';
import '../jobs/data/job_repository.dart';

/// Rider duty state.
///
/// Going online does two things together: starts GPS pings AND tells the
/// backend. Both matter — dispatch can't offer jobs to a rider it can't see,
/// and the admin live map needs the pings.
class OnlineState {
  final bool isOnline;
  final bool busy;
  final String? error;
  const OnlineState({this.isOnline = false, this.busy = false, this.error});

  OnlineState copyWith({bool? isOnline, bool? busy, String? error}) => OnlineState(
        isOnline: isOnline ?? this.isOnline,
        busy: busy ?? false,
        error: error,
      );
}

class OnlineController extends StateNotifier<OnlineState> {
  final JobRepository _jobs;
  final LocationService _loc;
  OnlineController(this._jobs, this._loc) : super(const OnlineState());

  Future<void> goOnline() async {
    state = state.copyWith(busy: true, error: null);
    try {
      final ok = await _loc.start();
      if (!ok) {
        state = state.copyWith(
          busy: false,
          error: 'Location permission is required to go online. '
              'Enable it in Settings, then try again.');
        return;
      }
      await _jobs.setStatus('online');
      state = const OnlineState(isOnline: true);
    } catch (e) {
      await _loc.stop();
      state = state.copyWith(busy: false, error: e.toString());
    }
  }

  Future<void> goOffline() async {
    state = state.copyWith(busy: true, error: null);
    try {
      await _jobs.setStatus('offline');
    } catch (_) {
      // Still stop pings locally even if the call fails.
    }
    await _loc.stop();
    state = const OnlineState(isOnline: false);
  }

  Future<void> toggle() => state.isOnline ? goOffline() : goOnline();

  /// Sync from the server profile on app start.
  void hydrate(String serverStatus) {
    final on = serverStatus == 'online' || serverStatus == 'busy';
    if (on && !_loc.isRunning) _loc.start();
    state = OnlineState(isOnline: on);
  }
}

final onlineControllerProvider =
    StateNotifierProvider<OnlineController, OnlineState>((ref) => OnlineController(
        ref.watch(jobRepositoryProvider), ref.watch(locationServiceProvider)));
