import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/models/review.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/state_views.dart';
import '../../reviews/presentation/reviews_section.dart';
import '../../reviews/review_service.dart';
import '../application/admin_service.dart';
import 'admin_home_screen.dart';

final _moderationLogProvider = StreamProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) => ref.watch(adminServiceProvider).watchModerationLog(),
);

final _reportsProvider = FutureProvider.autoDispose.family<List<PhotoReport>, String>(
  (ref, photoId) => ref.watch(adminServiceProvider).reportsFor(photoId),
);

/// Reported photos (auto-hidden at 3 reports), hidden photos, reported or
/// hidden reviews, and the audit log.
class AdminModerationScreen extends ConsumerWidget {
  const AdminModerationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: AdminGate(
        title: 'Moderation',
        child: Column(
          children: [
            const TabBar(isScrollable: true, tabs: [Tab(text: 'Needs review'), Tab(text: 'Hidden'), Tab(text: 'Reviews'), Tab(text: 'Log')]),
            Expanded(
              child: TabBarView(children: [
                _PhotoQueue(provider: flaggedPhotosProvider, empty: 'No reported photos waiting for review.'),
                _PhotoQueue(provider: hiddenPhotosProvider, empty: 'No hidden photos.'),
                const _ReviewQueue(),
                const _Log(),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoQueue extends ConsumerWidget {
  const _PhotoQueue({required this.provider, required this.empty});
  final StreamProvider<List<QuestPhoto>> provider;
  final String empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(provider).when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(message: friendlyError(e)),
          data: (photos) => photos.isEmpty
              ? EmptyView(icon: Icons.verified_user_outlined, title: 'All clear', message: empty)
              : ListView.separated(
                  padding: Space.page.copyWith(top: Space.md, bottom: Space.xxl),
                  itemCount: photos.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Space.md),
                  itemBuilder: (_, i) => _ModerationCard(photo: photos[i]),
                ),
        );
  }
}

class _ModerationCard extends ConsumerStatefulWidget {
  const _ModerationCard({required this.photo});
  final QuestPhoto photo;

  @override
  ConsumerState<_ModerationCard> createState() => _ModerationCardState();
}

class _ModerationCardState extends ConsumerState<_ModerationCard> {
  bool _busy = false;

  Future<void> _act(bool hide) async {
    final ok = await confirm(
      context,
      title: hide ? 'Hide this photo?' : 'Restore this photo?',
      message: hide
          ? 'It will be removed from the public gallery. The owner keeps it in their stash.'
          : 'It will be visible in the gallery again if the owner made it public. Existing reports stay on record.',
      confirmLabel: hide ? 'Hide' : 'Restore',
      destructive: hide,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ref.read(adminServiceProvider).moderate(widget.photo.id, hide: hide);
      if (mounted) showSnack(context, hide ? 'Photo hidden.' : 'Photo restored.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    final reports = ref.watch(_reportsProvider(p.id));
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(aspectRatio: 4 / 3, child: StorageImage(path: p.storagePath)),
          Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${p.questTitle.isEmpty ? 'Quest photo' : p.questTitle} · ${p.cafeName}', style: text.titleSmall),
                Text('By ${p.ownerName.isEmpty ? 'an explorer' : p.ownerName} · ${p.reportCount} report(s) · ${p.visibility}${p.hidden ? ' · hidden' : ''}',
                    style: text.bodySmall),
                if (p.note != null && p.note!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Note: ${p.note}')),
                const SizedBox(height: Space.xs),
                reports.when(
                  loading: () => const LinearProgressIndicator(minHeight: 2),
                  error: (e, _) => Text(friendlyError(e), style: text.bodySmall?.copyWith(color: AppColors.error)),
                  data: (list) => Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final r in list) Chip(label: Text(r.reason), visualDensity: VisualDensity.compact),
                  ]),
                ),
                const SizedBox(height: Space.sm),
                Row(children: [
                  if (!p.hidden)
                    FilledButton.icon(onPressed: _busy ? null : () => _act(true), icon: const Icon(Icons.visibility_off_outlined), label: const Text('Hide'))
                  else
                    FilledButton.icon(onPressed: _busy ? null : () => _act(false), icon: const Icon(Icons.visibility_outlined), label: const Text('Restore')),
                  const SizedBox(width: Space.sm),
                  if (!p.hidden)
                    OutlinedButton(onPressed: _busy ? null : () => _act(false), child: const Text('Dismiss reports')),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Log extends ConsumerWidget {
  const _Log();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = DateFormat('MMM d, h:mm a');
    return ref.watch(_moderationLogProvider).when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(message: friendlyError(e)),
          data: (rows) => rows.isEmpty
              ? const EmptyView(icon: Icons.history, title: 'No actions yet', message: 'Hide and restore actions appear here.')
              : ListView(children: [
                  for (final r in rows)
                    ListTile(
                      leading: Icon(r['action'] == 'hide' ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      title: Text(r['reviewId'] != null ? '${r['action']} · review ${r['reviewId']}' : '${r['action']} · photo ${r['photoId']}'),
                      subtitle: Text([
                        if (r['createdAt'] case final Timestamp t) fmt.format(t.toDate()),
                        '${r['reportCount'] ?? 0} report(s)',
                        'admin ${(r['adminUid'] as String? ?? '').padRight(6).substring(0, 6)}',
                      ].join(' · ')),
                    ),
                ]),
        );
  }
}

/// Reported reviews first, then hidden ones, each with Hide / Restore.
class _ReviewQueue extends ConsumerWidget {
  const _ReviewQueue();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flagged = ref.watch(flaggedReviewsProvider);
    final hidden = ref.watch(hiddenReviewsProvider);
    if (flagged.hasError || hidden.hasError) return ErrorView(message: friendlyError((flagged.error ?? hidden.error)!));
    if (flagged.value == null || hidden.value == null) return const LoadingView();
    final seen = <String>{};
    final reviews = [...flagged.value!, ...hidden.value!].where((r) => seen.add(r.id)).toList();
    if (reviews.isEmpty) {
      return const EmptyView(icon: Icons.verified_user_outlined, title: 'All clear', message: 'No reported or hidden reviews.');
    }
    return ListView.separated(
      padding: Space.page.copyWith(top: Space.md, bottom: Space.xxl),
      itemCount: reviews.length,
      separatorBuilder: (_, _) => const SizedBox(height: Space.md),
      itemBuilder: (_, i) => _ReviewModerationCard(review: reviews[i]),
    );
  }
}

class _ReviewModerationCard extends ConsumerStatefulWidget {
  const _ReviewModerationCard({required this.review});
  final Review review;

  @override
  ConsumerState<_ReviewModerationCard> createState() => _ReviewModerationCardState();
}

class _ReviewModerationCardState extends ConsumerState<_ReviewModerationCard> {
  bool _busy = false;

  Future<void> _act(bool hide) async {
    final ok = await confirm(
      context,
      title: hide ? 'Hide this review?' : 'Restore this review?',
      message: hide
          ? 'It disappears from the café page and stops counting toward the rating. The author still sees it.'
          : 'It shows on the café page and counts toward the rating again. Existing reports stay on record.',
      confirmLabel: hide ? 'Hide' : 'Restore',
      destructive: hide,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ref.read(reviewServiceProvider).moderate(widget.review.id, hide: hide);
      if (mounted) showSnack(context, hide ? 'Review hidden.' : 'Review restored.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.review;
    final reasons = ref.watch(reviewReportReasonsProvider(r.id));
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.cafeName.isEmpty ? 'Café review' : r.cafeName, style: text.titleSmall),
            Text('By ${r.authorName} · ${r.reportCount} report(s)${r.hidden ? ' · hidden' : ''}', style: text.bodySmall),
            const SizedBox(height: Space.xs),
            StarRating(value: r.rating.toDouble()),
            if (r.text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(r.text)),
            const SizedBox(height: Space.xs),
            reasons.when(
              loading: () => const LinearProgressIndicator(minHeight: 2),
              error: (e, _) => Text(friendlyError(e), style: text.bodySmall?.copyWith(color: AppColors.error)),
              data: (list) => Wrap(spacing: 6, runSpacing: 4, children: [
                for (final reason in list) Chip(label: Text(reason), visualDensity: VisualDensity.compact),
              ]),
            ),
            const SizedBox(height: Space.sm),
            Row(children: [
              if (!r.hidden)
                FilledButton.icon(onPressed: _busy ? null : () => _act(true), icon: const Icon(Icons.visibility_off_outlined), label: const Text('Hide'))
              else
                FilledButton.icon(onPressed: _busy ? null : () => _act(false), icon: const Icon(Icons.visibility_outlined), label: const Text('Restore')),
              const SizedBox(width: Space.sm),
              if (!r.hidden)
                OutlinedButton(onPressed: _busy ? null : () => _act(false), child: const Text('Dismiss reports')),
            ]),
          ],
        ),
      ),
    );
  }
}
