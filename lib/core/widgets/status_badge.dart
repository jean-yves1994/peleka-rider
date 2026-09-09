import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Status pill. Monochrome for in-flight states; delivery *outcomes* keep a
/// small amount of colour so "delivered" and "failed" aren't identical to a
/// rider glancing at their phone.
class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge(this.status, {super.key});

  Color _bg() => switch (status) {
        'delivered' => AppColors.successBg,
        'cancelled' || 'failed_pickup' || 'failed_delivery' || 'returned' => AppColors.errorBg,
        'pending_payment' => AppColors.warningBg,
        _ => AppColors.cloud,
      };

  Color _fg() => switch (status) {
        'delivered' => AppColors.success,
        'cancelled' || 'failed_pickup' || 'failed_delivery' || 'returned' => AppColors.error,
        'pending_payment' => AppColors.warning,
        _ => AppColors.charcoal,
      };

  String _label() {
    if (status == 'pending_payment') return 'Unpaid';
    if (status == 'rider_en_route_to_pickup') return 'To pickup';
    return status.replaceAll('_', ' ').split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: _bg(), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 6, height: 6,
              decoration: BoxDecoration(color: _fg(), shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(_label(), style: TextStyle(
              color: _fg(), fontWeight: FontWeight.w600, fontSize: 11)),
        ]),
      );
}
