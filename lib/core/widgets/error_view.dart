import 'package:flutter/material.dart';
import '../api/app_exception.dart';
import '../theme/app_theme.dart';

/// Full-screen / in-list failure state.
///
/// Takes the raw caught object and maps it safely — screens never format an
/// exception by hand, so no technical text can leak.
class ErrorView extends StatelessWidget {
  final Object? error;
  final VoidCallback? onRetry;
  final bool scrollable;

  const ErrorView({super.key, required this.error, this.onRetry, this.scrollable = true});

  @override
  Widget build(BuildContext context) {
    final e = AppException.from(error);

    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 52),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 58, height: 58,
          decoration: const BoxDecoration(color: AppColors.cloud, shape: BoxShape.circle),
          child: Icon(_iconFor(e.kind), size: 25, color: AppColors.silver),
        ),
        const SizedBox(height: 16),
        Text(e.message, textAlign: TextAlign.center, style: const TextStyle(
            fontSize: 15.5, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
        if (e.hint != null) ...[
          const SizedBox(height: 6),
          Text(e.hint!, textAlign: TextAlign.center, style: const TextStyle(
              fontSize: 12.5, color: AppColors.ash, height: 1.45)),
        ],
        if (onRetry != null && e.canRetry) ...[
          const SizedBox(height: 20),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Try again'),
            onPressed: onRetry),
        ],
      ]),
    );

    return scrollable ? ListView(children: [body]) : Center(child: body);
  }

  static IconData _iconFor(AppErrorKind kind) => switch (kind) {
        AppErrorKind.offline => Icons.wifi_off_rounded,
        AppErrorKind.timeout => Icons.hourglass_empty_rounded,
        AppErrorKind.unauthorised => Icons.lock_outline_rounded,
        AppErrorKind.forbidden => Icons.block_rounded,
        AppErrorKind.notFound => Icons.search_off_rounded,
        AppErrorKind.conflict => Icons.sync_problem_rounded,
        AppErrorKind.rateLimited => Icons.timer_outlined,
        AppErrorKind.server => Icons.cloud_off_rounded,
        _ => Icons.error_outline_rounded,
      };
}

/// Neutral empty state — deliberately never shows server error text.
class QuietEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const QuietEmpty({
    super.key, required this.icon, required this.title, required this.message,
    this.actionLabel, this.onAction,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 48),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 58, height: 58,
            decoration: const BoxDecoration(color: AppColors.cloud, shape: BoxShape.circle),
            child: Icon(icon, size: 25, color: AppColors.silver),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(
              fontSize: 15.5, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(
              fontSize: 12.5, color: AppColors.ash, height: 1.45)),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ]),
      );
}

/// Snackbar helpers — use instead of building one with `e.toString()`.
extension FriendlyMessenger on BuildContext {
  void showError(Object? error) {
    final e = AppException.from(error);
    // The router already redirects on auth failure; a "session ended" snackbar
    // sliding in mid-navigation is just noise.
    if (e.isAuth) return;
    final text = e.hint == null ? e.message : '${e.message}. ${e.hint}';
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 4)));
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
