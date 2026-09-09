import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/error_view.dart';
import '../../core/widgets/peleka_button.dart';
import '../../core/widgets/peleka_card.dart';
import '../../core/widgets/peleka_text_field.dart';
import '../auth/data/auth_repository.dart';
import '../auth/domain/user.dart';
import '../auth/presentation/auth_view_model.dart';
import '../dashboard/online_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _S();
}

class _S extends ConsumerState<ProfileScreen> {
  bool _saving = false;
  // Cached so the screen keeps rendering during the logout transition
  // instead of collapsing to a spinner or a black frame.
  RiderUser? _lastUser;

  Future<void> _edit() async {
    final u = ref.read(authViewModelProvider).user!;
    final n = TextEditingController(text: u.fullName);
    final p = TextEditingController(text: u.phone ?? '');
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      // NOTE: named `ctx`, not `_`. Dart 3.7+ treats `_` as a non-binding
      // wildcard, so `MediaQuery.of(_)` no longer compiles.
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4,
                decoration: BoxDecoration(
                    color: AppColors.mist, borderRadius: BorderRadius.circular(4)))),
            const SizedBox(height: 16),
            const Text('Edit profile', style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
            const SizedBox(height: 16),
            PelekaTextField(label: 'Full name', controller: n, prefixIcon: Icons.person_outline),
            const SizedBox(height: 12),
            PelekaTextField(label: 'Phone', controller: p,
                prefixIcon: Icons.phone_outlined, keyboardType: TextInputType.phone),
            const SizedBox(height: 20),
            PelekaButton(label: 'Save', loading: _saving, onPressed: () async {
              setState(() => _saving = true);
              try {
                await ref.read(authRepositoryProvider).updateProfile(
                    fullName: n.text.trim(),
                    phone: p.text.trim().isEmpty ? null : p.text.trim());
                await ref.read(authViewModelProvider.notifier).refresh();
                if (mounted) Navigator.pop(context);
              } catch (e) {
                if (mounted) context.showError(e);
              } finally {
                if (mounted) setState(() => _saving = false);
              }
            }),
          ]))),
    );
  }

  Future<void> _password() async {
    final c = TextEditingController();
    final x = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4,
                decoration: BoxDecoration(
                    color: AppColors.mist, borderRadius: BorderRadius.circular(4)))),
            const SizedBox(height: 16),
            const Text('Change password', style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
            const SizedBox(height: 16),
            PelekaTextField(label: 'Current password', controller: c,
                obscureText: true, prefixIcon: Icons.lock_outline),
            const SizedBox(height: 12),
            PelekaTextField(label: 'New password', controller: x,
                obscureText: true, prefixIcon: Icons.lock_outline),
            const SizedBox(height: 8),
            const Text('At least 8 chars, letter + number.',
                style: TextStyle(color: AppColors.ash, fontSize: 12)),
            const SizedBox(height: 20),
            PelekaButton(label: 'Update password', onPressed: () async {
              try {
                await ref.read(authRepositoryProvider)
                    .changePassword(current: c.text, next: x.text);
                if (mounted) {
                  Navigator.pop(context);
                  context.showMessage('Password updated');
                }
              } catch (e) {
                if (mounted) context.showError(e);
              }
            }),
          ]))),
    );
  }

  /// Sign out.
  ///
  /// Go offline FIRST (stops GPS, tells dispatch), then navigate while this
  /// widget is still alive, then clear auth state. Navigating after the state
  /// flip risks using a deactivated context — that's what produced the black
  /// screen previously.
  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text("You'll go offline and stop receiving job offers."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dctx, true),
            child: const Text('Sign out')),
        ]));
    if (ok != true || !mounted) return;

    try {
      await ref.read(onlineControllerProvider.notifier).goOffline();
    } catch (_) {}

    if (mounted) context.go('/login');
    await ref.read(authViewModelProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(authViewModelProvider).user;
    if (u != null) _lastUser = u;
    final shown = u ?? _lastUser;

    if (shown == null) {
      return const Scaffold(
        backgroundColor: AppColors.snow,
        body: Center(child: CircularProgressIndicator()));
    }

    final ini = shown.fullName
        .split(' ').map((w) => w.isEmpty ? '' : w[0]).take(2).join().toUpperCase();

    return Scaffold(
      backgroundColor: AppColors.snow,
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        PelekaCard(
          padding: const EdgeInsets.all(22),
          child: Column(children: [
            Container(
              width: 84, height: 84,
              decoration: BoxDecoration(
                  color: AppColors.black, borderRadius: BorderRadius.circular(28)),
              child: Center(child: Text(ini, style: const TextStyle(
                  color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)))),
            const SizedBox(height: 14),
            Text(shown.fullName, style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
            const SizedBox(height: 3),
            Text(shown.email ?? shown.phone ?? '',
                style: const TextStyle(fontSize: 13, color: AppColors.ash)),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _stat('${shown.completedJobs}', 'Deliveries'),
              Container(width: 1, height: 34, color: AppColors.cloud),
              _stat(shown.ratingAvg > 0 ? shown.ratingAvg.toStringAsFixed(1) : '—', 'Rating'),
              Container(width: 1, height: 34, color: AppColors.cloud),
              _stat('${shown.ratingCount}', 'Reviews'),
            ]),
            const SizedBox(height: 18),
            OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('Edit profile'),
                onPressed: _edit),
          ])),
        const SizedBox(height: 16),
        if (shown.vehicleType != null)
          PelekaCard(child: Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                  color: AppColors.cloud, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.two_wheeler, size: 19, color: AppColors.charcoal)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('VEHICLE', style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w800,
                  color: AppColors.ash, letterSpacing: 1)),
              const SizedBox(height: 3),
              Text('${shown.vehicleType}'
                  '${shown.vehiclePlate != null ? " · ${shown.vehiclePlate}" : ""}',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.charcoal)),
            ])),
          ])),
        const SizedBox(height: 20),
        _label('Account'),
        _row(Icons.lock_outline, 'Change password', onTap: _password),
        _row(Icons.notifications_outlined, 'Notifications',
            onTap: () => context.push('/notifications')),
        _row(Icons.history, 'Delivery history', onTap: () => context.go('/earnings')),
        const SizedBox(height: 20),
        _label('Support'),
        _row(Icons.help_outline, 'Help & support', onTap: () {}),
        _row(Icons.verified_user_outlined, 'Privacy policy', onTap: () {}),
        const SizedBox(height: 20),
        _row(Icons.logout, 'Sign out', color: AppColors.error, onTap: _logout),
        const SizedBox(height: 20),
        const Center(child: Text('Peleka Rider · v1.0.0 · Kigali',
            style: TextStyle(color: AppColors.silver, fontSize: 11))),
      ]));
  }

  Widget _stat(String value, String label) => Column(children: [
        Text(value, style: const TextStyle(
            fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.charcoal)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.ash)),
      ]);

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.only(left: 4, top: 8, bottom: 8),
        child: Text(s.toUpperCase(), style: const TextStyle(
            color: AppColors.ash, fontSize: 11,
            fontWeight: FontWeight.w700, letterSpacing: 1)));

  Widget _row(IconData i, String l, {VoidCallback? onTap, Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: PelekaCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          onTap: onTap,
          child: Row(children: [
            Icon(i, size: 19, color: color ?? AppColors.charcoal),
            const SizedBox(width: 14),
            Expanded(child: Text(l, style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600,
                color: color ?? AppColors.charcoal))),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.silver),
          ])));
}
