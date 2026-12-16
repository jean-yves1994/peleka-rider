import 'package:dio/dio.dart';

/// The only error type screens ever see.
///
/// Every failure is funnelled through [AppException.from] and comes out with a
/// message written for a rider, not a developer. `toString()` deliberately
/// returns the friendly message, so even a stray `'$e'` in a widget is safe.
class AppException implements Exception {
  final String message;
  final String? hint;
  final AppErrorKind kind;
  final String? code;
  final int? status;
  final Object? cause;

  const AppException({
    required this.message,
    required this.kind,
    this.hint,
    this.code,
    this.status,
    this.cause,
  });

  bool get isAuth => kind == AppErrorKind.unauthorised;
  bool get canRetry =>
      kind == AppErrorKind.offline ||
      kind == AppErrorKind.timeout ||
      kind == AppErrorKind.server;

  @override
  String toString() => message;

  static AppException from(Object? error) {
    if (error is AppException) return error;
    if (error is DioException) {
      final inner = error.error;
      if (inner is AppException) return inner;
      return _fromDio(error);
    }
    return const AppException(
      message: 'Something went wrong',
      hint: 'Please try again.',
      kind: AppErrorKind.unknown,
    );
  }

  static AppException _fromDio(DioException e) {
    if (e.type == DioExceptionType.badResponse) return _fromStatus(e);

    if (e.type == DioExceptionType.cancel) {
      return AppException(message: 'Request cancelled', kind: AppErrorKind.cancelled, cause: e);
    }

    // Match the timeout family by NAME. Dio keeps adding members
    // (`transformTimeout` is a recent one), and naming each explicitly breaks
    // this file every time the package gains a case.
    if (e.type.name.toLowerCase().contains('timeout')) {
      return AppException(
        message: 'Connection is slow',
        hint: 'That took too long. Try again in a moment.',
        kind: AppErrorKind.timeout, cause: e,
      );
    }

    final text = (e.message ?? '').toLowerCase();
    if (e.type == DioExceptionType.connectionError ||
        text.contains('socket') || text.contains('failed host lookup')) {
      return AppException(
        message: 'No internet connection',
        hint: 'Check your mobile data and try again.',
        kind: AppErrorKind.offline, cause: e,
      );
    }

    return AppException(
      message: 'Something went wrong',
      hint: 'Please try again.',
      kind: AppErrorKind.unknown, cause: e,
    );
  }

  static AppException _fromStatus(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;

    String? code;
    String? serverMessage;
    if (data is Map) {
      final err = data['error'];
      if (err is Map) {
        code = err['code']?.toString();
        serverMessage = err['message']?.toString();
      }
    }

    final isLogin = e.requestOptions.path.endsWith('/api/auth/login') ||
        e.requestOptions.path.endsWith('/auth/login');

    // Avoid account enumeration: do not reveal whether an email/phone exists,
    // whether its password is wrong, or whether the account is restricted.
    // Keep the message useful without exposing account/security state.
    if (isLogin && status != 429 && status != null && status >= 400 && status < 500) {
      return AppException(
        message: "We couldn't sign you in",
        hint: 'Check your email or phone number and password. If you still need help, contact dispatch.',
        kind: AppErrorKind.validation,
        code: 'SIGN_IN_FAILED',
        status: status,
        cause: e,
      );
    }

    final byCode = _byBusinessCode(code);
    if (byCode != null) return byCode;

    switch (status) {
      case 400:
      case 422:
        return AppException(
          message: _presentable(serverMessage) ? serverMessage! : "That didn't work",
          hint: _presentable(serverMessage) ? null : 'Please check the details and try again.',
          kind: AppErrorKind.validation, code: code, status: status, cause: e,
        );
      case 401:
        return AppException(
          message: 'Your session has ended', hint: 'Please sign in again.',
          kind: AppErrorKind.unauthorised, code: code, status: status, cause: e,
        );
      case 403:
        return AppException(
          message: "You don't have access to this",
          hint: 'Contact dispatch if you think this is a mistake.',
          kind: AppErrorKind.forbidden, code: code, status: status, cause: e,
        );
      case 404:
        return AppException(
          message: 'Not found', hint: 'This may have been reassigned.',
          kind: AppErrorKind.notFound, code: code, status: status, cause: e,
        );
      case 409:
        final technicalTransition = serverMessage?.toLowerCase().startsWith('illegal transition:') == true;
        return AppException(
          message: technicalTransition
              ? 'This shipment step is no longer available'
              : (_presentable(serverMessage) ? serverMessage! : 'This has already changed'),
          hint: technicalTransition
              ? 'Refresh the shipment to see the latest status and next step.'
              : 'Pull down to refresh and see the latest.',
          kind: AppErrorKind.conflict, code: code, status: status, cause: e,
        );
      case 413:
        return AppException(
          message: 'That photo is too large', hint: 'Please retake it.',
          kind: AppErrorKind.validation, code: code, status: status, cause: e,
        );
      case 429:
        return AppException(
          message: 'Too many attempts', hint: 'Please wait a moment before trying again.',
          kind: AppErrorKind.rateLimited, code: code, status: status, cause: e,
        );
      default:
        if (status != null && status >= 500) {
          return AppException(
            message: 'Service temporarily unavailable',
            hint: 'This is on our side. Please try again shortly.',
            kind: AppErrorKind.server, code: code, status: status, cause: e,
          );
        }
        return AppException(
          message: 'Something went wrong', hint: 'Please try again.',
          kind: AppErrorKind.unknown, code: code, status: status, cause: e,
        );
    }
  }

  static AppException? _byBusinessCode(String? code) {
    if (code == null) return null;
    switch (code.toUpperCase()) {
      case 'UNAUTHENTICATED':
      case 'UNAUTHORIZED':
      case 'TOKEN_EXPIRED':
        return const AppException(
          message: 'Your session has ended', hint: 'Please sign in again.',
          kind: AppErrorKind.unauthorised);
      case 'INVALID_CREDENTIALS':
        return const AppException(
          message: 'Incorrect email or password',
          hint: 'Please check your details and try again.',
          kind: AppErrorKind.validation);
      case 'ACCOUNT_SUSPENDED':
        return const AppException(
          message: 'Your account is suspended', hint: 'Please contact dispatch.',
          kind: AppErrorKind.forbidden);
      case 'ASSIGNMENT_EXPIRED':
      case 'ASSIGNMENT_TAKEN':
        return const AppException(
          message: 'This job is no longer available',
          hint: 'It expired or went to another rider.',
          kind: AppErrorKind.conflict);
      case 'INVALID_STATUS_TRANSITION':
        return const AppException(
          message: "That step isn't available yet",
          hint: 'Pull down to refresh and try again.',
          kind: AppErrorKind.conflict);
      case 'RIDER_NOT_AT_PICKUP':
        return const AppException(
          message: 'You are not at the pickup location',
          hint: 'Go to the pickup point and refresh your GPS location before confirming.',
          kind: AppErrorKind.validation);
      case 'RIDER_NOT_AT_DELIVERY':
        return const AppException(
          message: 'You are not at the delivery location',
          hint: 'Go to the delivery point and refresh your GPS location before confirming.',
          kind: AppErrorKind.validation);
      case 'GPS_LOCATION_REQUIRED':
        return const AppException(
          message: 'Your current location is required',
          hint: 'Turn on GPS and allow precise location access, then try again.',
          kind: AppErrorKind.validation);
      case 'PROOF_REQUIRED':
        return const AppException(
          message: 'A photo is required first', hint: 'Take a photo, then confirm.',
          kind: AppErrorKind.validation);
      // Infrastructure problems: never expose the cause to a rider.
      case 'DB_UNREACHABLE':
      case 'STORAGE_NOT_CONFIGURED':
      case 'STORAGE_UPLOAD_FAILED':
        return const AppException(
          message: 'Service temporarily unavailable',
          hint: 'This is on our side. Please try again shortly.',
          kind: AppErrorKind.server);
      default:
        return null;
    }
  }

  /// Guards against dumping raw technical text into the UI.
  static bool _presentable(String? s) {
    if (s == null) return false;
    final t = s.trim();
    if (t.isEmpty || t.length > 140) return false;
    final lower = t.toLowerCase();
    const leaks = ['exception', 'error:', 'stack', 'null', 'undefined', 'econn',
      'socket', 'dio', 'postgres', 'sql', 'http://', 'https://', '<html', '{', '}'];
    return !leaks.any(lower.contains);
  }
}

enum AppErrorKind {
  offline, timeout, unauthorised, forbidden, notFound,
  validation, conflict, rateLimited, server, cancelled, unknown,
}
