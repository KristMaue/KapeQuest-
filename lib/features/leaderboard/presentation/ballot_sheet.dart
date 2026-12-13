import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/week.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/state_views.dart';
import '../../checkin/check_in_service.dart';
import '../../discovery/application/cafe_service.dart';
import '../../notifications/notification_service.dart';
import '../application/vote_service.dart';

/// SDD BallotSheet: order up to five cafés visited this week.
/// Celebrates with confetti once the ballot is saved.
Future<void> showBallotSheet(BuildContext context, WidgetRef ref, {String? addCafeId}) async {
  final outcome = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: _BallotSheet(addCafeId: addCafeId)),
  );
  if (outcome == null || !context.mounted) return;
  Haptics.success();
  await celebrate(
    context,
    title: outcome == 'cast' ? 'Vote cast!' : 'Ballot updated',
    message: 'Your ranking counts toward this week’s Café of the Week. You can edit it until Sunday 11:59 PM.',
    hero: Icon(Icons.how_to_vote_rounded, size: 56, color: AppColors.terracotta),
    buttonLabel: 'Done',
  );
  if (context.mounted) await askForPushIfUseful(context, ref);
}

class _BallotSheet extends ConsumerStatefulWidget {
  const _BallotSheet({this.addCafeId});
  final String? addCafeId;

  @override
  ConsumerState<_BallotSheet> createState() => _BallotSheetState();
}

class _BallotSheetState extends ConsumerState<_BallotSheet> {
  List<String>? _ranks;
  List<String> _original = const [];
  bool _busy = false;

  void _init(Map<String, String> eligible, List<String> existing) {
    if (_ranks != null) return;
    _original = existing.where(eligible.containsKey).toList();
    final ranks = [..._original];
    final add = widget.addCafeId;
    if (add != null && eligible.containsKey(add) && !ranks.contains(add) && ranks.length < 5) ranks.add(add);
    _ranks = ranks;
  }

  bool get _changed => _ranks != null && (_ranks!.length != _original.length || !List.generate(_ranks!.length, (i) => _ranks![i] == _original[i]).every((x) => x));

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ref.read(voteServiceProvider).castBallot(_ranks!);
      if (mounted) Navigator.of(context).pop(_original.isEmpty ? 'cast' : 'updated');
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, friendlyError(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final eligibleAsync = ref.watch(weekCheckinsProvider);
    final ballot = ref.watch(myBallotProvider);
    final cafes = {for (final c in ref.watch(activeCafesProvider).value ?? const <Cafe>[]) c.id: c};
    final open = PhWeek.isVotingOpen(DateTime.now());

    if (eligibleAsync.isLoading || ballot.isLoading) return const LoadingView();
    if (eligibleAsync.hasError) return ErrorView(message: friendlyError(eligibleAsync.error!));
    final eligible = eligibleAsync.value ?? const {};
    _init(eligible, ballot.value?.rankings ?? const []);
    final ranks = _ranks!;
    final others = eligible.keys.where((id) => !ranks.contains(id)).toList();
    String nameOf(String id) => cafes[id]?.name ?? eligible[id] ?? 'Café';

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
            children: [
              Text('Rank your cafés', style: AppTypography.headline),
              const SizedBox(height: Space.xxs),
              Text(
                'Pick up to 5 cafés you checked in at this week and drag to order them. 1st gets 5 points, 5th gets 1.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
              ),
              const SizedBox(height: Space.md),
              if (!open)
                const InlineNotice(message: 'Voting for this week has closed. A new round opens Monday 12:00 AM.')
              else if (eligible.isEmpty)
                const EmptyView(
                  icon: Icons.storefront_outlined,
                  title: 'No visits this week yet',
                  message: 'Check in at a café this week, then come back to rank it.',
                )
              else ...[
                Text('YOUR RANKING', style: AppTypography.overline.copyWith(color: AppColors.inkMuted)),
                const SizedBox(height: Space.xs),
                if (ranks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.md),
                    child: Text('Add cafés from the list below.', style: Theme.of(context).textTheme.bodySmall),
                  ),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: ranks.length,
                  onReorderItem: (from, to) {
                    Haptics.toggle();
                    setState(() {
                      ranks.insert(to, ranks.removeAt(from));
                    });
                  },
                  itemBuilder: (context, i) {
                    final id = ranks[i];
                    return Container(
                      key: ValueKey(id),
                      margin: const EdgeInsets.only(bottom: Space.xs),
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.all(Radii.sm), boxShadow: Shadows.soft),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: i == 0 ? AppColors.gold : AppColors.foam,
                          child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w700, color: i == 0 ? Colors.white : AppColors.roast)),
                        ),
                        title: Text(nameOf(id), maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${5 - i} point${5 - i == 1 ? '' : 's'}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: 'Remove ${nameOf(id)}',
                            icon: const Icon(Icons.remove_circle_outline_rounded),
                            onPressed: () => setState(() => ranks.removeAt(i)),
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle_rounded, semanticLabel: 'Drag to reorder')),
                          ),
                        ]),
                      ),
                    );
                  },
                ),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  Text('VISITED THIS WEEK', style: AppTypography.overline.copyWith(color: AppColors.inkMuted)),
                  const SizedBox(height: Space.xs),
                  for (final id in others)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CafeCover(url: cafes[id]?.coverUrl, storagePath: cafes[id]?.coverPhotoPath, width: 44, height: 44, radius: const BorderRadius.all(Radii.sm), iconSize: 18),
                      title: Text(nameOf(id)),
                      trailing: TextButton.icon(
                        onPressed: ranks.length >= 5
                            ? null
                            : () {
                                Haptics.toggle();
                                setState(() => ranks.add(id));
                              },
                        icon: const Icon(Icons.add_rounded),
                        label: Text(ranks.length >= 5 ? 'Full' : 'Add'),
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
        if (open && eligible.isNotEmpty)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.md),
              child: KqButton(
                label: _original.isEmpty ? 'Submit ballot' : 'Update ballot',
                icon: Icons.how_to_vote_rounded,
                variant: KqButtonVariant.accent,
                loading: _busy,
                done: !_changed && _original.isNotEmpty,
                doneLabel: 'Voted',
                onPressed: ranks.isEmpty || !_changed ? null : _submit,
              ),
            ),
          ),
      ],
    );
  }
}
