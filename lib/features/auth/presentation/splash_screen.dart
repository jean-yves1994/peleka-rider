import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';

/// Pure loading screen — it does NOT navigate.
///
/// The router's `redirect` moves the rider to /login or /home the moment auth
/// bootstrap finishes. Having the splash navigate as well produced duelling
/// navigation and an infinite spinner.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        backgroundColor: AppColors.black,
        body: Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            RichText(
              text: const TextSpan(
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 1),
                children: [
                  TextSpan(text: 'PELEKA', style: TextStyle(color: Colors.white)),
                  TextSpan(text: '.', style: TextStyle(color: Colors.white54)),
                ])),
            const SizedBox(height: 6),
            const Text('RIDER',
                style: TextStyle(color: Colors.white54, fontSize: 12, letterSpacing: 4)),
            const SizedBox(height: 40),
            const SizedBox(width: 24, height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white)),
          ])),
      );
}
