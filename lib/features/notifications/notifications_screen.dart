import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/error_view.dart';
import '../../core/widgets/format.dart';
import '../../core/widgets/peleka_card.dart';
import '../../core/widgets/skeleton.dart';
import '../auth/presentation/auth_view_model.dart';

final _notificationsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (!ref.watch(isAuthenticatedProvider)) return [];
  final res = await ref.watch(apiClientProvider)
      .get('/api/me/notifications', query: {'pageSize': 30});
  final list = res['data'];
  if (list is! List) return [];
  return list.map((e) => Map<String, dynamic>.from(e)).toList();
});

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_notificationsProvider);
    return Scaffold(
      backgroundColor: AppColors.snow,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home')),
        title: const Text('Notifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: 'Mark all read',
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).patch('/api/me/notifications', body: {});
                ref.invalidate(_notificationsProvider);
              } catch (_) {}
            }),
        ]),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(_notificationsProvider),
        child: async.when(
          loading: () => const SkeletonList(count: 4),
          error: (e, _) => ErrorView(
              error: e, onRetry: () => ref.invalidate(_notificationsProvider)),
          data: (rows) {
            if (rows.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 70),
                QuietEmpty(
                  icon: Icons.notifications_none,
                  title: 'No notifications',
                  message: "You're all caught up."),
              ]);
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final n = rows[i];
                final read = n['read_at'] != null;
                final shipmentId = n['data']?['shipment_id']?.toString();
                return PelekaCard(
                  color: read ? Colors.white : AppColors.cloud,
                  onTap: () async {
                    if (!read) {
                      try {
                        await ref.read(apiClientProvider)
                            .patch('/api/me/notifications/${n['id']}/read');
                        ref.invalidate(_notificationsProvider);
                      } catch (_) {}
                    }
                    if (shipmentId != null && context.mounted) {
                      context.push('/job/$shipmentId');
                    }
                  },
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                          color: read ? AppColors.cloud : AppColors.black,
                          borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.notifications_outlined, size: 16,
                          color: read ? AppColors.silver : Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${n['title'] ?? ''}', style: TextStyle(
                            fontSize: 14,
                            fontWeight: read ? FontWeight.w500 : FontWeight.w700,
                            color: AppColors.charcoal)),
                        const SizedBox(height: 2),
                        Text('${n['body'] ?? ''}', style: const TextStyle(
                            fontSize: 12, color: AppColors.graphite)),
                        const SizedBox(height: 4),
                        Text(relative(DateTime.tryParse('${n['created_at']}')),
                            style: const TextStyle(fontSize: 11, color: AppColors.silver)),
                      ])),
                    if (!read)
                      Container(width: 8, height: 8, decoration: const BoxDecoration(
                          color: AppColors.black, shape: BoxShape.circle)),
                  ]));
              });
          })),
    );
  }
}
