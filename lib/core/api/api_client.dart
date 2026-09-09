import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../storage/secure_storage.dart';
import 'app_exception.dart';

const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://peleka-server.vercel.app',
);

/// Every method throws [AppException] and nothing else — screens never see a
/// DioException, a status code, or a server stack trace.
class ApiClient {
  final Dio dio;
  final SecureStorage _st;
  Completer<String?>? _rc;

  ApiClient(this._st)
      : dio = Dio(BaseOptions(
          baseUrl: kApiBaseUrl,
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 30),
          contentType: 'application/json',
          responseType: ResponseType.json,
          headers: {
            // ngrok's free tier serves an HTML interstitial to anything that
            // looks like a browser. Harmless on Vercel.
            'ngrok-skip-browser-warning': 'true',
            'User-Agent': 'PelekaRiderApp/1.0 (Dart; Flutter)',
          },
        )) {
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (o, h) async {
        final t = await _st.readAccessToken();
        if (t != null && o.headers['Authorization'] == null) {
          o.headers['Authorization'] = 'Bearer $t';
        }
        if (kDebugMode) debugPrint('[api] → ${o.method} ${o.uri}');
        h.next(o);
      },

      onResponse: (r, h) {
        // A tunnel warning page returns HTML with a 200.
        if (r.data is String && (r.data as String).trimLeft().startsWith('<')) {
          return h.reject(DioException(
            requestOptions: r.requestOptions, response: r,
            error: const AppException(
              message: 'Service temporarily unavailable',
              hint: 'This is on our side. Please try again shortly.',
              kind: AppErrorKind.server),
          ));
        }
        h.next(r);
      },

      onError: (err, h) async {
        final req = err.requestOptions;
        final is401 = err.response?.statusCode == 401;
        final retried = req.extra['retried'] == true;
        final isRefresh = req.path.endsWith('/api/auth/refresh');

        if (is401 && !retried && !isRefresh) {
          final rt = await _st.readRefreshToken();
          // Signed out — report quietly rather than thrashing the refresh endpoint.
          if (rt == null) {
            return h.reject(DioException(
              requestOptions: req, response: err.response,
              error: const AppException(
                message: 'Your session has ended', hint: 'Please sign in again.',
                kind: AppErrorKind.unauthorised, code: 'UNAUTHENTICATED'),
            ));
          }
          try {
            final nt = await _refresh();
            if (nt != null) {
              req.extra['retried'] = true;
              req.headers['Authorization'] = 'Bearer $nt';
              return h.resolve(await dio.fetch(req));
            }
          } catch (_) {}
        }

        final friendly = AppException.from(err);
        if (kDebugMode) {
          debugPrint('[api] ✗ ${req.method} ${req.uri} '
              '→ ${friendly.status ?? err.type.name} ${friendly.code ?? ''}');
        }
        h.reject(DioException(
          requestOptions: req, response: err.response, error: friendly, type: err.type));
      },
    ));
  }

  Future<String?> _refresh() async {
    if (_rc != null) return _rc!.future;
    _rc = Completer<String?>();
    try {
      final rt = await _st.readRefreshToken();
      if (rt == null) {
        throw const AppException(
          message: 'Your session has ended', kind: AppErrorKind.unauthorised);
      }
      final res = await Dio(BaseOptions(
        baseUrl: kApiBaseUrl,
        headers: {
          'ngrok-skip-browser-warning': 'true',
          'User-Agent': 'PelekaRiderApp/1.0 (Dart; Flutter)',
        },
      )).post('/api/auth/refresh', data: {'refresh_token': rt});
      final data = res.data['data'];
      await _st.writeTokens(access: data['access_token'], refresh: data['refresh_token']);
      _rc!.complete(data['access_token']);
      return data['access_token'];
    } catch (_) {
      await _st.clear();
      _rc!.complete(null);
      return null;
    } finally {
      final d = _rc;
      _rc = null;
      d?.future.ignore();
    }
  }

  Future<Map<String, dynamic>> get(String p, {Map<String, dynamic>? query}) =>
      _run(() => dio.get(p, queryParameters: query));
  Future<Map<String, dynamic>> post(String p, {Object? body}) =>
      _run(() => dio.post(p, data: body));
  Future<Map<String, dynamic>> patch(String p, {Object? body}) =>
      _run(() => dio.patch(p, data: body));
  Future<Map<String, dynamic>> delete(String p) => _run(() => dio.delete(p));
  Future<Map<String, dynamic>> postForm(String p, FormData form) =>
      _run(() => dio.post(p, data: form));

  Future<Map<String, dynamic>> _run(Future<Response> Function() call) async {
    try {
      return _unwrap(await call());
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Map<String, dynamic> _unwrap(Response r) =>
      r.data is Map<String, dynamic> ? r.data : {'success': true, 'data': r.data};
}

final apiClientProvider =
    Provider<ApiClient>((ref) => ApiClient(ref.watch(secureStorageProvider)));
