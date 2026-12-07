import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/community.dart';
import '../../../shared/widgets/state_views.dart';
import '../notification_service.dart';

/// In-app inbox: rewards, level-ups, badges, weekly announcements.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static IconData _icon(String type) => switch (type) {
        'stamp' => Icons.local_cafe_rounded,
        'quest' => Icons.workspace_premium_rounded,
        'badge' => Icons.military_tech_rounded,
        'level' => Icons.trending_up_rounded,
        'cafe_of_week' => Icons.emoji_events_rounded,
        'new_quests' => Icons.flag_rounded,
        'vote_reminder' => Icons.how_to_vote_rounded,
        'moderation' => Icons.shield_outlined,
        _ => Icons.notifications_rounded,
      };

  String _when(DateTime? t) {
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    if (d.inDays < 7) return '${d.inDays}d ago';
    return DateFormat.MMMd().format(t);
  }

  void _open(BuildContext context, WidgetRef ref, AppNotification n) {
    if (!n.read) ref.read(inboxActionsProvider).markRead(n.id);
    if (n.cafeId != null) {
      context.push(Routes.cafe(n.cafeId!));
    } else if (n.route != null) {
      n.route!.startsWith('/admin') ? context.push(n.route!) : context.go(n.route!);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(inboxProvider);
    final unread = ref.watch(unreadCountProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () => ref.read(inboxActionsProvider).markAllRead(inbox.value ?? const []),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: inbox.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(inboxProvider)),
        data: (list) => list.isEmpty
            ? const EmptyView(
                icon: Icons.notifications_none_rounded,
                title: 'All caught up',
                message: 'Stamps, badges, level-ups and weekly announcements will show up here.',
              )
            : ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(indent: 72),
                itemBuilder: (context, i) {
                  final n = list[i];
                  return Dismissible(
                    key: ValueKey(n.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: AppColors.error,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: Space.lg),
                      child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                    ),
                    onDismissed: (_) => ref.read(inboxActionsProvider).delete(n.id),
                    child: ListTile(
                      tileColor: n.read ? null : AppColors.terracotta.withValues(alpha: 0.06),
                      leading: CircleAvatar(
                        backgroundColor: n.read ? AppColors.foam : AppColors.terracotta.withValues(alpha: 0.15),
                        child: Icon(_icon(n.type), color: AppColors.roast, size: 20),
                      ),
                      title: Text(n.title, style: TextStyle(fontWeight: n.read ? FontWeight.w500 : FontWeight.w700)),
                      subtitle: Text('${n.body}\n${_when(n.createdAt)}'),
                      isThreeLine: true,
                      onTap: () => _open(context, ref, n),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
