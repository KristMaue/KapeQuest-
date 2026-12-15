import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/haptics.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/review.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/state_views.dart';
import '../../authentication/application/auth_providers.dart';
import '../../passport/application/passport_services.dart';
import '../review_service.dart';

final _sectionTitle = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: AppColors.ink);
final _small = TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted);

/// Read-only stars, with half stars for averages (4.5 shows four and a half).
class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.value, this.size = 16});
  final double value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final rounded = (value * 2).round() / 2;
    return Semantics(
      label: '${value.toStringAsFixed(1)} out of 5 stars',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(
              rounded >= i ? Icons.star_rounded : (rounded >= i - 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded),
              size: size,
              color: AppColors.goldDeep,
            ),
        ],
      ),
    );
  }
}

/// Compact "★ 4.5 · 12 reviews" line for the café title block. Shows
/// "No reviews yet" before the first review. Tapping jumps to the reviews.
class RatingSummaryLine extends StatelessWidget {
  const RatingSummaryLine({super.key, required this.rating, this.onTap});
  final CafeRating? rating;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = rating;
    final style = TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted);
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: r == null
              ? [Icon(Icons.star_outline_rounded, size: 16, color: AppColors.inkMuted), const SizedBox(width: 4), Text('No reviews yet', style: style)]
              : [
                  StarRating(value: r.average, size: 15),
                  const SizedBox(width: 6),
                  Text(r.averageLabel, style: style.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600)),
                  Text(' · ${r.countLabel}', style: style),
                ],
        ),
      ),
    );
  }
}

/// Reviews on the café page: rating summary, the user's own review (or a
/// button to write one once they've checked in), then the latest reviews.
class ReviewsSection extends ConsumerStatefulWidget {
  const ReviewsSection({super.key, required this.cafe});
  final Cafe cafe;

  @override
  ConsumerState<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends ConsumerState<ReviewsSection> {
  static const _preview = 3;
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final cafe = widget.cafe;
    final uid = ref.watch(authStateProvider).value?.uid;
    final mine = ref.watch(myReviewProvider(cafe.id)).value;
    final visited = ref.watch(myStampsProvider).value?.containsKey(cafe.id) ?? false;
    final isAdmin = ref.watch(isAdminProvider).value ?? false;
    final reviewsAsync = ref.watch(cafeReviewsProvider(cafe.id));
    final others = (reviewsAsync.value ?? const <Review>[]).where((r) => r.uid != uid).toList();
    final shown = _showAll ? others : others.take(_preview).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Reviews', style: _sectionTitle),
        const SizedBox(height: Space.xs),
        _Summary(rating: cafe.rating),
        const SizedBox(height: Space.sm),
        if (mine != null) ...[
          if (mine.hidden)
            const Padding(
              padding: EdgeInsets.only(bottom: Space.xs),
              child: InlineNotice.info(message: 'Your review is hidden while our team looks at reports. Only you and admins can see it.'),
            ),
          _ReviewTile(review: mine, own: true, cafe: cafe),
          const SizedBox(height: Space.sm),
        ] else if (visited)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: KqButton(
              label: 'Write a review',
              icon: Icons.rate_review_outlined,
              variant: KqButtonVariant.outline,
              onPressed: () => showReviewSheet(context, ref, cafe: cafe),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Row(children: [
              Icon(Icons.where_to_vote_outlined, size: 17, color: AppColors.inkMuted),
              const SizedBox(width: Space.xs),
              Expanded(child: Text('Check in here to leave a review. Only visitors can rate a café.', style: _small)),
            ]),
          ),
        if (reviewsAsync.hasError)
          Text(friendlyError(reviewsAsync.error!), style: _small.copyWith(color: AppColors.error))
        else if (reviewsAsync.isLoading && reviewsAsync.value == null)
          const Padding(padding: EdgeInsets.all(Space.md), child: Center(child: CircularProgressIndicator()))
        else if (others.isEmpty && mine == null)
          Text('Be the first to share what this café is like.', style: _small)
        else ...[
          for (final r in shown) ...[
            _ReviewTile(review: r, own: false, cafe: cafe, isAdmin: isAdmin),
            const SizedBox(height: Space.sm),
          ],
          if (others.length > _preview)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _showAll = !_showAll),
                child: Text(_showAll ? 'Show fewer' : 'Show all ${others.length} reviews'),
              ),
            ),
        ],
      ],
    );
  }
}

/// Big average with stars and the count, or a quiet placeholder.
class _Summary extends StatelessWidget {
  const _Summary({required this.rating});
  final CafeRating? rating;

  @override
  Widget build(BuildContext context) {
    final r = rating;
    if (r == null) return Text('No ratings yet.', style: _small);
    return Row(
      children: [
        Text(r.averageLabel, style: TextStyle(fontSize: 28, height: 34 / 28, fontWeight: FontWeight.w700, color: AppColors.ink)),
        const SizedBox(width: Space.sm),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StarRating(value: r.average, size: 18),
            Text('${r.countLabel} from visitors', style: _small),
          ],
        ),
      ],
    );
  }
}

enum _Action { edit, delete, report, hide }

class _ReviewTile extends ConsumerWidget {
  const _ReviewTile({required this.review, required this.own, required this.cafe, this.isAdmin = false});
  final Review review;
  final bool own;
  final Cafe cafe;
  final bool isAdmin;

  Future<void> _onAction(BuildContext context, WidgetRef ref, _Action a) async {
    final svc = ref.read(reviewServiceProvider);
    switch (a) {
      case _Action.edit:
        await showReviewSheet(context, ref, cafe: cafe, existing: review);
      case _Action.delete:
        final ok = await confirm(context,
            title: 'Delete your review?', message: 'Your rating and text will be removed from this café.', confirmLabel: 'Delete', destructive: true);
        if (!ok) return;
        try {
          await svc.delete(review.id);
          if (context.mounted) showSnack(context, 'Review deleted.');
        } catch (e) {
          if (context.mounted) showSnack(context, friendlyError(e), error: true);
        }
      case _Action.report:
        await _showReportDialog(context, ref, review.id);
      case _Action.hide:
        final ok = await confirm(context,
            title: 'Hide this review?',
            message: 'It stops counting toward the rating. You can restore it from Admin → Moderation.',
            confirmLabel: 'Hide',
            destructive: true);
        if (!ok) return;
        try {
          await svc.moderate(review.id, hide: true);
          if (context.mounted) showSnack(context, 'Review hidden.');
        } catch (e) {
          if (context.mounted) showSnack(context, friendlyError(e), error: true);
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final date = review.updatedAt ?? review.createdAt;
    final meta = [
      if (date != null) DateFormat('MMM d, y').format(date),
      if (review.edited) 'edited',
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.xs, Space.sm),
      decoration: BoxDecoration(
        color: own ? AppColors.parchment : AppColors.surface,
        borderRadius: Radii.card,
        border: Border.all(color: AppColors.latte),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(name: review.authorName, url: review.authorAvatarUrl, radius: 16),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(own ? 'Your review' : review.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: AppColors.ink)),
                    Row(children: [
                      StarRating(value: review.rating.toDouble(), size: 14),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Flexible(child: Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small)),
                      ],
                    ]),
                  ],
                ),
              ),
              PopupMenuButton<_Action>(
                tooltip: 'Review options',
                icon: Icon(Icons.more_vert_rounded, size: 20, color: AppColors.inkMuted),
                onSelected: (a) => _onAction(context, ref, a),
                itemBuilder: (_) => own
                    ? const [
                        PopupMenuItem(value: _Action.edit, child: Text('Edit')),
                        PopupMenuItem(value: _Action.delete, child: Text('Delete')),
                      ]
                    : [
                        const PopupMenuItem(value: _Action.report, child: Text('Report')),
                        if (isAdmin) const PopupMenuItem(value: _Action.hide, child: Text('Hide (admin)')),
                      ],
              ),
            ],
          ),
          if (review.text.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Padding(
              padding: const EdgeInsets.only(right: Space.xs),
              child: Text(review.text, style: TextStyle(fontSize: 14, height: 21 / 14, color: AppColors.ink)),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _showReportDialog(BuildContext context, WidgetRef ref, String reviewId) async {
  String? reason = reviewReportReasons.first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text('Report this review', style: AppTypography.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in reviewReportReasons)
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: r,
                // ignore: deprecated_member_use
                groupValue: reason,
                // ignore: deprecated_member_use
                onChanged: (v) => setState(() => reason = v),
                title: Text(r),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Report')),
        ],
      ),
    ),
  );
  if (ok != true || reason == null) return;
  try {
    await ref.read(reviewServiceProvider).report(reviewId, reason!);
    if (context.mounted) showSnack(context, 'Thanks. Our team will look at this review.');
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e), error: true);
  }
}

/// Bottom sheet to write or edit the user's review of [cafe].
Future<void> showReviewSheet(BuildContext context, WidgetRef ref, {required Cafe cafe, Review? existing}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ReviewSheet(cafe: cafe, existing: existing),
  );
  if (saved == true && context.mounted) {
    showSnack(context, existing == null ? 'Thanks for your review!' : 'Review updated.');
  }
}

class _ReviewSheet extends ConsumerStatefulWidget {
  const _ReviewSheet({required this.cafe, this.existing});
  final Cafe cafe;
  final Review? existing;

  @override
  ConsumerState<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends ConsumerState<_ReviewSheet> {
  late int _rating = widget.existing?.rating ?? 0;
  late final _text = TextEditingController(text: widget.existing?.text ?? '');
  bool _saving = false;
  String? _error;

  static const _labels = ['Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_rating == 0) {
      setState(() => _error = 'Tap the stars to choose a rating.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(reviewServiceProvider).submit(cafeId: widget.cafe.id, rating: _rating, text: _text.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.existing == null ? 'Rate ${widget.cafe.name}' : 'Edit your review', style: AppTypography.title),
            const SizedBox(height: 4),
            Text('Your name and photo show with your review.', style: _small),
            const SizedBox(height: Space.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: '$i star${i == 1 ? '' : 's'}',
                    iconSize: 40,
                    onPressed: _saving
                        ? null
                        : () {
                            Haptics.tap();
                            setState(() {
                              _rating = i;
                              _error = null;
                            });
                          },
                    icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded, color: AppColors.goldDeep),
                  ),
              ],
            ),
            Center(
              child: Text(
                _rating == 0 ? 'Tap to rate' : _labels[_rating - 1],
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _rating == 0 ? AppColors.inkMuted : AppColors.ink),
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _text,
              enabled: !_saving,
              minLines: 3,
              maxLines: 6,
              maxLength: Review.maxChars,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Your review (optional)',
                hintText: 'Coffee, vibe, Wi-Fi, seats, staff…',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.xs),
              InlineNotice(message: _error!),
            ],
            const SizedBox(height: Space.sm),
            KqButton(label: widget.existing == null ? 'Post review' : 'Save changes', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
