import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';

class HomeShell extends StatelessWidget {
  final Widget child;
  const HomeShell({super.key, required this.child});

  int _idx(String loc) {
    if (loc.startsWith('/offers')) return 1;
    if (loc.startsWith('/earnings')) return 2;
    if (loc.startsWith('/profile')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final idx = _idx(GoRouterState.of(context).matchedLocation);
    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: AppColors.cloud, width: 1)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, -2)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _N(icon: Icons.dashboard_outlined, active: Icons.dashboard,
                  label: 'Dashboard', sel: idx == 0, onTap: () => context.go('/home')),
              _N(icon: Icons.inbox_outlined, active: Icons.inbox,
                  label: 'Offers', sel: idx == 1, onTap: () => context.go('/offers')),
              _N(icon: Icons.account_balance_wallet_outlined, active: Icons.account_balance_wallet,
                  label: 'Earnings', sel: idx == 2, onTap: () => context.go('/earnings')),
              _N(icon: Icons.person_outline, active: Icons.person,
                  label: 'Profile', sel: idx == 3, onTap: () => context.go('/profile')),
            ]),
          ),
        ),
      ),
    );
  }
}

class _N extends StatelessWidget {
  final IconData icon;
  final IconData active;
  final String label;
  final bool sel;
  final VoidCallback onTap;
  const _N({required this.icon, required this.active, required this.label,
      required this.sel, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: sel ? AppColors.black : Colors.transparent,
                borderRadius: BorderRadius.circular(999)),
              child: Icon(sel ? active : icon, size: 21,
                  color: sel ? Colors.white : AppColors.silver)),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: sel ? AppColors.charcoal : AppColors.silver)),
          ]),
        ),
      );
}
