import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/auth_repository.dart';
import '../domain/user.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final RiderUser? user;
  final String? error;
  final bool loading;

  const AuthState({required this.status, this.user, this.error, this.loading = false});

  bool get isAuthenticated => status == AuthStatus.authenticated;

  AuthState copyWith({AuthStatus? status, RiderUser? user, String? error, bool? loading}) =>
      AuthState(
        status: status ?? this.status,
        user: user ?? this.user,
        error: error,
        loading: loading ?? false,
      );
}

class AuthViewModel extends StateNotifier<AuthState> {
  final AuthRepository _repo;
  AuthViewModel(this._repo) : super(const AuthState(status: AuthStatus.unknown)) {
    bootstrap();
  }

  Future<void> bootstrap() async {
    RiderUser? u;
    // Timeout so a stalled secure-storage read can't leave the app on splash.
    try { u = await _repo.currentUser().timeout(const Duration(seconds: 3)); } catch (_) {}
    state = AuthState(
      status: u == null ? AuthStatus.unauthenticated : AuthStatus.authenticated,
      user: u,
    );
  }

  Future<bool> login({String? email, String? phone, required String password}) async {
    state = state.copyWith(loading: true, error: null);
    try {
      final u = await _repo.login(email: email, phone: phone, password: password);
      if (u.role != 'rider') {
        await _repo.logout();
        state = const AuthState(
          status: AuthStatus.unauthenticated,
          error: 'This app is for riders. Use the customer app instead.',
        );
        return false;
      }
      state = AuthState(status: AuthStatus.authenticated, user: u);
      return true;
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
      return false;
    }
  }

  Future<void> refresh() async {
    if (!state.isAuthenticated) return;
    try {
      final u = await _repo.me();
      state = state.copyWith(user: u, status: AuthStatus.authenticated);
    } catch (_) {}
  }

  /// Sign out.
  ///
  /// State flips FIRST and synchronously. That single change stops every
  /// auth-guarded provider from calling the API (which is what produced the
  /// "401 Missing Bearer token" storm), and fires the router redirect. The
  /// server-side call happens after and is never awaited before navigating —
  /// a slow logout must not strand the rider on a dead dashboard.
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
    try { await _repo.logout(); } catch (_) {}
  }
}

final authViewModelProvider =
    StateNotifierProvider<AuthViewModel, AuthState>(
        (ref) => AuthViewModel(ref.watch(authRepositoryProvider)));

/// Single source of truth for "may I call the API right now?".
/// Data providers watch this instead of calling blindly.
final isAuthenticatedProvider =
    Provider<bool>((ref) => ref.watch(authViewModelProvider).isAuthenticated);
