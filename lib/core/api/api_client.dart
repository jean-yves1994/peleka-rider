import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../storage/secure_storage.dart';
import 'app_exception.dart';

const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://server.pelekaapp.com',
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
          },
        )) {
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (o, h) async {
        final isLogin = o.path.endsWith('/api/auth/login') || o.path.endsWith('/auth/login');
        final t = isLogin ? null : await _st.readAccessToken();
        if (t != null && o.headers['Authorization'] == null) {
          o.headers['Authorization'] = 'Bearer $t';
        }
        if (kDebugMode) debugPrint('[api] → ${o.method} ${o.uri}');
        h.next(o);
      },

      onError: (err, h) async {
        final req = err.requestOptions;
        final is401 = err.response?.statusCode == 401;
        final retried = req.extra['retried'] == true;
        final isRefresh = req.path.endsWith('/api/auth/refresh');
        final isLogin = req.path.endsWith('/api/auth/login') || req.path.endsWith('/auth/login');

        // Login failures must be handled as credential errors, never as an
        // expired-session event. A stale stored token must not trigger refresh.
        if (is401 && !retried && !isRefresh && !isLogin) {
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
          // Diagnostic details for API failures. Never print request headers or tokens.
          debugPrint('[api] ERROR DETAILS');
          debugPrint('[api] status: ${err.response?.statusCode}');
          final responseBody = err.response?.data;
          final responseText = responseBody?.toString() ?? '(empty)';
          debugPrint('[api] response: ${responseText.length > 1000 ? responseText.substring(0, 1000) : responseText}');
          debugPrint('[api] message: ${err.message}');
          debugPrint('[api] request content-type: ${req.contentType}');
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
      _run(() => dio.post(
        p,
        data: form,
        options: Options(contentType: Headers.multipartFormDataContentType),
      ));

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
