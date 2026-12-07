import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/state_views.dart';
import '../../authentication/application/auth_providers.dart';
import '../gallery_service.dart';

/// Grid of quest photos; tapping one opens [PhotoViewer].
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({super.key, required this.photos, this.showVisibility = false, this.padding = Space.page});
  final List<QuestPhoto> photos;
  final bool showVisibility;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 160, mainAxisSpacing: 6, crossAxisSpacing: 6),
      itemCount: photos.length,
      itemBuilder: (context, i) {
        final p = photos[i];
        return Semantics(
          button: true,
          label: 'Quest photo: ${p.questTitle} at ${p.cafeName}${showVisibility ? ', ${p.visibility}' : ''}',
          child: GestureDetector(
            onTap: () => PhotoViewer.open(context, p),
            child: ClipRRect(
              borderRadius: const BorderRadius.all(Radii.sm),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  StorageImage(path: p.storagePath, memCacheWidth: 360),
                  if (showVisibility)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(color: Color(0x992E1B12), shape: BoxShape.circle),
                        child: Icon(p.isPublic() ? Icons.public_rounded : Icons.lock_rounded, size: 14, color: Colors.white),
                      ),
                    ),
                  if (p.hidden)
                    const ColoredBox(
                      color: Color(0x99000000),
                      child: Center(child: Text('Hidden', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Full-screen photo with owner controls (visibility, delete) or Report.
class PhotoViewer extends ConsumerStatefulWidget {
  const PhotoViewer({super.key, required this.photo});
  final QuestPhoto photo;

  static Future<void> open(BuildContext context, QuestPhoto p) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => PhotoViewer(photo: p)));

  @override
  ConsumerState<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends ConsumerState<PhotoViewer> {
  late bool _public = widget.photo.isPublic();
  bool _busy = false;

  Future<void> _setPublic(bool v) async {
    setState(() {
      _busy = true;
      _public = v;
    });
    try {
      await ref.read(galleryServiceProvider).setVisibility(widget.photo.id, public: v);
      if (mounted) showSnack(context, v ? 'Photo is now public in the café gallery.' : 'Photo is now private.');
    } catch (e) {
      if (mounted) {
        setState(() => _public = !v);
        showSnack(context, friendlyError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirm(context,
        title: 'Delete this photo?',
        message: 'The photo is removed for good. Your stamp, XP and badges stay.',
        confirmLabel: 'Delete',
        destructive: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(galleryServiceProvider).delete(widget.photo.id);
      if (mounted) {
        Navigator.of(context).pop();
        showSnack(context, 'Photo deleted.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, friendlyError(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    final mine = ref.watch(authStateProvider).value?.uid == p.uid;
    final date = p.createdAt == null ? '' : DateFormat.yMMMd().format(p.createdAt!);
    return Scaffold(
      backgroundColor: AppColors.espresso,
      appBar: AppBar(
        backgroundColor: AppColors.espresso,
        foregroundColor: AppColors.cream,
        title: Text(p.cafeName, style: AppTypography.title.copyWith(color: AppColors.cream)),
        actions: [
          if (!mine)
            IconButton(tooltip: 'Report photo', icon: const Icon(Icons.flag_outlined), onPressed: () => showReportDialog(context, ref, p.id)),
          if (mine) IconButton(tooltip: 'Delete photo', icon: const Icon(Icons.delete_outline_rounded), onPressed: _busy ? null : _delete),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: InteractiveViewer(child: Center(child: StorageImage(path: p.storagePath, fit: BoxFit.contain, memCacheWidth: 1400)))),
          Container(
            width: double.infinity,
            color: AppColors.cream,
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(p.questTitle, style: AppTypography.title),
                  const SizedBox(height: 2),
                  Text([if (!mine && p.ownerName.isNotEmpty) 'by ${p.ownerName.split(' ').first}', if (date.isNotEmpty) date].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall),
                  if (p.note != null && p.note!.isNotEmpty) ...[
                    const SizedBox(height: Space.xs),
                    Text('“${p.note}”', style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
                  ],
                  if (mine) ...[
                    const SizedBox(height: Space.sm),
                    if (p.hidden)
                      const InlineNotice(message: 'This photo was hidden after reports and is under review. Only you and admins can see it.'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _public,
                      onChanged: _busy || p.hidden ? null : _setPublic,
                      activeThumbColor: AppColors.roast,
                      title: Text(_public ? 'Public' : 'Private'),
                      subtitle: Text(_public ? 'Shown in ${p.cafeName}’s gallery.' : 'Only you can see this photo.'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Report flow: pick a reason; the server prevents duplicate reports and
/// hides the photo after three.
Future<void> showReportDialog(BuildContext context, WidgetRef ref, String photoId) async {
  String? reason = reportReasons.first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: const Text('Report this photo', style: AppTypography.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in reportReasons)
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
    await ref.read(galleryServiceProvider).report(photoId, reason!);
    if (context.mounted) showSnack(context, 'Thanks. Our team will review this photo.');
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e), error: true);
  }
}

/// Shown right after a quest is accepted: choose Public or Private.
Future<void> showPrivacyChoice(BuildContext context, WidgetRef ref, {required String photoId, required bool currentlyPublic}) async {
  final choice = await showModalBottomSheet<bool>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Share your quest photo?', style: AppTypography.headline),
            const SizedBox(height: Space.xs),
            Text('Public photos appear in the café’s gallery. Private photos are only visible to you. You can change this later in your Passport.',
                style: Theme.of(c).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
            const SizedBox(height: Space.lg),
            KqButton(
              label: currentlyPublic ? 'Keep public' : 'Make public',
              icon: Icons.public_rounded,
              variant: currentlyPublic ? KqButtonVariant.primary : KqButtonVariant.outline,
              onPressed: () => Navigator.pop(c, true),
            ),
            const SizedBox(height: Space.sm),
            KqButton(
              label: currentlyPublic ? 'Make private' : 'Keep private',
              icon: Icons.lock_outline_rounded,
              variant: currentlyPublic ? KqButtonVariant.outline : KqButtonVariant.primary,
              onPressed: () => Navigator.pop(c, false),
            ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || choice == currentlyPublic) return;
  try {
    await ref.read(galleryServiceProvider).setVisibility(photoId, public: choice);
    if (context.mounted) showSnack(context, choice ? 'Your photo is now in the café gallery.' : 'Your photo is private.');
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e), error: true);
  }
}
