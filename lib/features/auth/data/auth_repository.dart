import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/storage/secure_storage.dart';
import '../domain/user.dart';

class AuthRepository {
  final ApiClient _api;
  final SecureStorage _st;
  AuthRepository(this._api, this._st);

  Future<RiderUser?> currentUser() async {
    try {
      final s = await _st.readUser();
      if (s == null) return null;
      return RiderUser.fromJson(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  Future<RiderUser> login({String? email, String? phone, required String password}) async {
    final b = <String, dynamic>{'password': password};
    if (email != null && email.isNotEmpty) b['email'] = email;
    if (phone != null && phone.isNotEmpty) b['phone'] = phone;
    final res = await _api.post('/api/auth/login', body: b);
    final d = res['data'];
    await _st.writeTokens(access: d['access_token'], refresh: d['refresh_token']);
    final u = RiderUser.fromJson(d['user']);
    await _st.writeUser(jsonEncode(u.toJson()));
    return u;
  }

  /// Full profile — merges the user row with rider_profile fields
  /// (rating, completed jobs, vehicle) which live in a separate table.
  Future<RiderUser> me() async {
    final res = await _api.get('/api/me');
    final data = Map<String, dynamic>.from(res['data']);
    final merged = <String, dynamic>{
      ...Map<String, dynamic>.from(data['user'] ?? {}),
      ...Map<String, dynamic>.from(data['profile'] ?? data['rider_profile'] ?? {}),
    };
    final u = RiderUser.fromJson(merged);
    await _st.writeUser(jsonEncode(u.toJson()));
    return u;
  }

  Future<RiderUser> updateProfile({String? fullName, String? phone}) async {
    final b = <String, dynamic>{};
    if (fullName != null) b['full_name'] = fullName;
    if (phone != null) b['phone'] = phone;
    final res = await _api.patch('/api/me', body: b);
    final u = RiderUser.fromJson(Map<String, dynamic>.from(res['data']['user']));
    await _st.writeUser(jsonEncode(u.toJson()));
    return u;
  }

  Future<void> changePassword({required String current, required String next}) async {
    await _api.post('/api/me/password',
        body: {'current_password': current, 'new_password': next});
  }

  Future<void> logout() async {
    try { await _api.post('/api/auth/logout', body: {}); } catch (_) {}
    await _st.clear();
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
    (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(secureStorageProvider)));
