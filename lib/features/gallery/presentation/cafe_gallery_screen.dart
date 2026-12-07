import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/sub_header.dart';
import '../../authentication/application/auth_providers.dart';
import '../../discovery/application/cafe_service.dart';
import '../gallery_service.dart';
import 'photo_viewer.dart';

/// Result returned when the user taps "Add quest photo": the café page
/// scrolls to its quest card (photos can only come from the live quest camera).
const galleryAddPhotoResult = 'quest';

/// Figma "Cafe Photo Gallery": public quest photos for one café.
class CafeGalleryScreen extends ConsumerWidget {
  const CafeGalleryScreen({super.key, required this.cafeId});
  final String cafeId;

  /// Server rule (functions/src/gallery.ts AUTO_HIDE_REPORTS).
  static const autoHideReports = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cafe = ref.watch(cafeProvider(cafeId)).value;
    final photos = ref.watch(cafeGalleryProvider(cafeId));
    final count = photos.value?.length;

    return Scaffold(
      body: Column(
        children: [
          const BrandBar(),
          SubHeader(
            title: 'Quest Gallery',
            subtitle: '${cafe?.name ?? 'Café'} · Public',
            safeTop: false,
            action: RoundIconButton(
              tooltip: 'Add quest photo',
              dark: true,
              onTap: () => context.pop(galleryAddPhotoResult),
              child: SvgPicture.asset('assets/figma/camera_add.svg', width: 20, height: 20),
            ),
          ),
          Expanded(
            child: photos.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(cafeGalleryProvider(cafeId))),
              data: (list) => ListView(
                padding: const EdgeInsets.all(Space.md),
                children: [
                  _PolicyNote(count: count ?? 0),
                  const SizedBox(height: Space.md),
                  if (list.isEmpty)
                    const EmptyView(
                      icon: Icons.photo_library_outlined,
                      title: 'No public photos yet',
                      message: 'Complete this café’s quest and share your photo to be the first in the gallery.',
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: list.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        mainAxisExtent: 214,
                      ),
                      itemBuilder: (_, i) => _PhotoCard(photo: list[i]),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicyNote extends StatelessWidget {
  const _PolicyNote({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.parchment,
        borderRadius: Radii.card,
        border: Border.all(color: AppColors.latte),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Public quest captures only · ${CafeGalleryScreen.autoHideReports} reports auto-hide for review.',
              style: TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted),
            ),
          ),
          const SizedBox(width: Space.sm),
          Text(
            '$count photo${count == 1 ? '' : 's'}',
            style: const TextStyle(fontFamily: AppTypography.mono, fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w500, color: AppColors.roast),
          ),
        ],
      ),
    );
  }
}

class _PhotoCard extends ConsumerWidget {
  const _PhotoCard({required this.photo});
  final QuestPhoto photo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handle = '@${photo.ownerName.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_')}';
    // The server refuses reports on your own photo; owners manage theirs in the viewer.
    final mine = ref.watch(authStateProvider).value?.uid == photo.uid;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: Radii.card, side: const BorderSide(color: AppColors.latte)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 160,
            child: Semantics(
              button: true,
              label: 'Quest photo by ${photo.ownerName}: ${photo.questTitle}',
              child: InkWell(
                onTap: () => PhotoViewer.open(context, photo),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    StorageImage(path: photo.storagePath, memCacheWidth: 400),
                    if (photo.hidden)
                      const ColoredBox(
                        color: Color(0x99000000),
                        child: Center(child: Text('Hidden', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(handle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
                  ),
                  if (!mine)
                    IconButton(
                      tooltip: 'Report photo',
                      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                      padding: EdgeInsets.zero,
                      icon: SvgPicture.asset('assets/figma/flag.svg', width: 18, height: 18),
                      onPressed: () => showReportDialog(context, ref, photo.id),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
