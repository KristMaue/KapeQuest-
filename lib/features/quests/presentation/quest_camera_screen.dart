import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/haptics.dart';
import '../../../shared/models/levels.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/models/rewards.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/countdown.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/sub_header.dart';
import '../../cafe/presentation/cafe_details_screen.dart';
import '../../discovery/application/cafe_service.dart';
import '../../explore/presentation/widgets/cafe_card.dart';
import '../../gallery/gallery_service.dart';
import '../../notifications/notification_service.dart';
import '../../passport/application/passport_services.dart';
import '../application/quest_service.dart';

/// SDD QuestCamera, laid out per Figma "Weekly Cafe Quest". In-app capture
/// only: there is deliberately no gallery picker. The 30-minute window is
/// enforced by the server; the countdown here mirrors it.
class QuestCameraScreen extends ConsumerStatefulWidget {
  const QuestCameraScreen({super.key, required this.cafeId});
  final String cafeId;

  @override
  ConsumerState<QuestCameraScreen> createState() => _QuestCameraScreenState();
}

class _QuestCameraScreenState extends ConsumerState<QuestCameraScreen> with WidgetsBindingObserver {
  CameraController? _camera;
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;
  String? _cameraError;
  Uint8List? _captured;
  bool _busy = false;
  String? _stage;
  bool _flashOn = false;

  /// Chosen before capture (Figma "Photo Visibility"); applied once the
  /// server accepts the quest, because the server decides the default.
  bool _public = true;
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _camera;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      c.dispose();
      _camera = null;
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    try {
      if (_cameras.isEmpty) _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _cameraError = 'No camera found on this device.');
        return;
      }
      final controller = CameraController(
        _cameras[_cameraIndex % _cameras.length],
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      try {
        await controller.setFlashMode(_flashOn ? FlashMode.always : FlashMode.off);
      } on CameraException {
        // Some cameras (front, emulators) have no flash.
      }
      setState(() {
        _camera = controller;
        _cameraError = null;
      });
    } on CameraException catch (e) {
      setState(() => _cameraError = e.code == 'CameraAccessDenied' || e.code == 'CameraAccessDeniedWithoutPrompt'
          ? 'Camera access is off. Allow camera access for KapeQuest in Settings to complete quests.'
          : 'Couldn’t start the camera (${e.code}).');
    }
  }

  Future<void> _flip() async {
    if (_cameras.length < 2) return;
    Haptics.tap();
    _cameraIndex++;
    final old = _camera;
    setState(() => _camera = null);
    await old?.dispose();
    await _initCamera();
  }

  Future<void> _toggleFlash() async {
    final c = _camera;
    if (c == null || !c.value.isInitialized) return;
    final next = !_flashOn;
    try {
      await c.setFlashMode(next ? FlashMode.always : FlashMode.off);
      setState(() => _flashOn = next);
    } on CameraException {
      if (mounted) showSnack(context, 'This camera has no flash.');
    }
  }

  Future<void> _shoot() async {
    final c = _camera;
    if (c == null || !c.value.isInitialized || c.value.isTakingPicture) return;
    try {
      HapticFeedback.mediumImpact();
      final file = await c.takePicture();
      final bytes = await file.readAsBytes();
      setState(() => _captured = bytes);
    } on CameraException catch (e) {
      if (mounted) showSnack(context, 'Couldn’t take the photo (${e.code}). Try again.', error: true);
    }
  }

  /// "Skip Quest · Keep Visit Stamp": the check-in stamp is already saved;
  /// leaving just lets the quest window run out.
  Future<void> _skip() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Skip this quest?', style: AppTypography.title),
        content: const Text('Your visit stamp from today’s check-in stays. You can start the quest again later this week.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep going')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Skip quest')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    ref.read(activeQuestProvider.notifier).set(null);
    context.pop();
  }

  Future<void> _submit(QuestSession session) async {
    final raw = _captured;
    if (raw == null) return;
    if (session.needsNote && _note.text.trim().length < 3) {
      showSnack(context, 'Add a short note for this quest (at least 3 characters).', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _stage = 'Compressing photo…';
    });
    final svc = ref.read(questServiceProvider);
    try {
      final jpeg = await svc.compress(raw);
      final result = await svc.submit(
        session,
        jpeg,
        note: session.needsNote ? _note.text.trim() : null,
        onStage: (s) => mounted ? setState(() => _stage = s) : null,
      );
      // Clear the session only after the celebration: clearing it now would
      // rebuild this screen into its "No quest running" view behind the dialog.
      final active = ref.read(activeQuestProvider.notifier);
      final serverPublic = result.visibility == 'public';
      if (serverPublic != _public) {
        try {
          await ref.read(galleryServiceProvider).setVisibility(result.photoId, public: _public);
        } catch (e) {
          if (mounted) showSnack(context, 'Quest saved, but the photo visibility didn’t change: ${friendlyError(e)}', error: true);
        }
      }
      if (!mounted) {
        active.set(null);
        return;
      }
      await celebrate(
        context,
        title: result.returnVisit ? 'Quest complete!' : 'Gold stamp earned!',
        message: session.title,
        hero: const StampSeal(state: StampState.gold, size: 84),
        rewards: [
          RewardLine(Icons.bolt_rounded, '+${result.xpAwarded} XP', color: AppColors.terracotta),
          for (final b in result.badges) RewardLine(Icons.military_tech_rounded, 'Badge: $b', color: AppColors.goldDeep),
          for (final c in result.combos) RewardLine(Icons.auto_awesome_rounded, 'Combo complete: $c', color: AppColors.goldDeep),
          if (result.levelUp) RewardLine(Icons.trending_up_rounded, 'Level up: ${result.levelTitle}', color: AppColors.success),
          RewardLine(_public ? Icons.public_rounded : Icons.lock_outline_rounded,
              _public ? 'Photo shown in the café gallery' : 'Photo kept private', color: AppColors.inkMuted),
        ],
      );
      if (!mounted) {
        active.set(null);
        return;
      }
      await askForPushIfUseful(context, ref);
      active.set(null);
      if (mounted) context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stage = null;
      });
      final msg = friendlyError(e);
      final timeUp = msg.startsWith('Time is up');
      if (timeUp) ref.read(activeQuestProvider.notifier).set(null);
      Haptics.error();
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.error_outline_rounded, color: AppColors.error),
          title: const Text('Quest not accepted', style: AppTypography.title),
          content: Text(msg),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(timeUp ? 'Back to café' : 'OK'))],
        ),
      );
      if (timeUp && mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(activeQuestProvider);
    if (session == null || session.cafeId != widget.cafeId) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyView(
          icon: Icons.timer_off_outlined,
          title: 'No quest running',
          message: 'Start the quest from the café page to open the camera.',
          actionLabel: 'Back',
          onAction: () => context.pop(),
        ),
      );
    }

    final cafe = ref.watch(cafeProvider(widget.cafeId)).value;
    final quest = ref.watch(questProvider(session.questId)).value;
    final returnVisit = ref.watch(myStampsProvider).value?[widget.cafeId]?.isGold() ?? false;
    final area = cafe == null ? null : cafeArea(cafe.address);

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: AppColors.cream,
        body: Stack(
          children: [
            Column(
              children: [
                SubHeader(
                  title: 'Weekly Cafe Quest',
                  subtitle: cafe == null ? null : [cafe.name, ?area].join(' · '),
                  onBack: _busy ? () {} : null,
                  action: _TimerChip(target: session.expiresAt),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.lg),
                    children: [
                      if (quest != null)
                        QuestCard(
                          quest: quest,
                          rewardLabel: returnVisit ? '+${XpRewards.returnVisitQuest} XP · return visit' : 'Gold Stamp +${quest.xpReward} XP',
                        )
                      else
                        _SessionCard(session: session),
                      const SizedBox(height: Space.md),
                      _cameraCard(),
                      if (_captured != null && session.needsNote) ...[
                        const SizedBox(height: Space.md),
                        TextField(
                          controller: _note,
                          maxLength: 140,
                          decoration: const InputDecoration(hintText: 'Your one-line review, rating or shoutout'),
                        ),
                      ],
                      const SizedBox(height: Space.md),
                      _VisibilityCard(public: _public, onChanged: _busy ? null : (v) => setState(() => _public = v)),
                      const SizedBox(height: Space.lg),
                      if (_captured == null) _shutter() else _reviewBar(session),
                    ],
                  ),
                ),
              ],
            ),
            if (_busy)
              Positioned.fill(
                child: ColoredBox(
                  color: const Color(0xAA000000),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(color: AppColors.cream),
                      const SizedBox(height: Space.md),
                      Text(_stage ?? 'Working…', style: const TextStyle(color: AppColors.cream)),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cameraCard() {
    final captured = _captured;
    final c = _camera;
    final live = captured == null && c != null && c.value.isInitialized;
    Widget content;
    if (captured != null) {
      content = Image.memory(captured, fit: BoxFit.cover);
    } else if (_cameraError != null) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Text(_cameraError!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.onCharcoal, fontSize: 14, height: 20 / 14)),
        ),
      );
    } else if (!live) {
      content = const Center(child: CircularProgressIndicator(color: AppColors.cream));
    } else {
      final size = c.value.previewSize;
      content = size == null
          ? Center(child: CameraPreview(c))
          : FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              // previewSize is reported in landscape; the phone is portrait.
              child: SizedBox(width: size.height, height: size.width, child: CameraPreview(c)),
            );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: ColoredBox(
          color: AppColors.charcoal,
          child: Stack(
            fit: StackFit.expand,
            children: [
              content,
              Positioned(
                left: 12,
                top: 12,
                child: _OverlayChip(
                  dot: captured == null ? AppColors.terracotta : AppColors.sage,
                  label: captured == null ? 'Live Camera' : 'Captured',
                ),
              ),
              if (live) ...[
                Positioned(
                  right: 12,
                  top: 12,
                  child: _OverlayButton(
                    tooltip: _flashOn ? 'Flash on' : 'Flash off',
                    icon: _flashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                    onTap: _toggleFlash,
                  ),
                ),
                if (_cameras.length > 1)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: _OverlayButton(tooltip: 'Switch camera', icon: Icons.cameraswitch_outlined, onTap: _flip),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _shutter() {
    final ready = _camera?.value.isInitialized ?? false;
    return Column(
      children: [
        Semantics(
          button: true,
          enabled: ready,
          label: 'Take photo',
          child: GestureDetector(
            onTap: ready ? _shoot : null,
            child: Container(
              width: 76,
              height: 76,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ready ? AppColors.roast : AppColors.latte, width: 3)),
              child: DecoratedBox(
                decoration: BoxDecoration(color: ready ? AppColors.roast : AppColors.latte, shape: BoxShape.circle),
                child: Center(child: SvgPicture.asset('assets/figma/camera.svg', width: 26, height: 26, colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn))),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.xs),
        const Text('Tap shutter to capture', style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: _busy ? null : _skip,
          child: const Text('Skip Quest · Keep Visit Stamp',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.terracotta, decoration: TextDecoration.underline, decorationColor: AppColors.terracotta)),
        ),
      ],
    );
  }

  Widget _reviewBar(QuestSession session) {
    return Row(
      children: [
        Expanded(
          child: KqButton(
            label: 'Retake',
            icon: Icons.refresh_rounded,
            variant: KqButtonVariant.outline,
            onPressed: _busy ? null : () => setState(() => _captured = null),
          ),
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: KqButton(
            label: 'Submit',
            icon: Icons.send_rounded,
            loading: _busy,
            onPressed: session.expired ? null : () => _submit(session),
          ),
        ),
      ],
    );
  }
}

/// Caramel countdown pill in the header; turns terracotta under 5 minutes.
class _TimerChip extends StatelessWidget {
  const _TimerChip({required this.target});
  final DateTime target;

  @override
  Widget build(BuildContext context) {
    return Countdown(
      target: target,
      onDone: () => Haptics.error(),
      builder: (context, left) {
        final low = left < const Duration(minutes: 5);
        return Semantics(
          label: 'Time left ${left.inMinutes} minutes',
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: low ? AppColors.terracotta : AppColors.caramel, borderRadius: const BorderRadius.all(Radii.pill)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.timer_outlined, size: 14, color: low ? Colors.white : AppColors.ink),
              const SizedBox(width: 4),
              Text(Countdown.format(left, compact: true),
                  style: TextStyle(fontFamily: AppTypography.mono, fontSize: 13, fontWeight: FontWeight.w500, color: low ? Colors.white : AppColors.ink)),
            ]),
          ),
        );
      },
    );
  }
}

/// Shown while the quest document loads: the session already has the text.
class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});
  final QuestSession session;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(session.title, style: const TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: AppColors.ink)),
        if (session.instructions.isNotEmpty && session.instructions != session.title) ...[
          const SizedBox(height: 4),
          Text(session.instructions, style: const TextStyle(fontSize: 14, height: 21 / 14, color: AppColors.inkMuted)),
        ],
      ]),
    );
  }
}

class _OverlayChip extends StatelessWidget {
  const _OverlayChip({required this.dot, required this.label});
  final Color dot;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: const BoxDecoration(color: Color(0x99240D01), borderRadius: BorderRadius.all(Radii.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, color: Colors.white)),
        ]),
      );
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({required this.tooltip, required this.icon, required this.onTap});
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: const Color(0x99240D01),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: Colors.white, semanticLabel: tooltip))),
        ),
      );
}

/// Figma "Photo Visibility": Public / Private segmented pills.
class _VisibilityCard extends StatelessWidget {
  const _VisibilityCard({required this.public, required this.onChanged});
  final bool public;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(bool value, String label, IconData icon) {
      final selected = public == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: selected ? AppColors.roast : Colors.transparent,
            borderRadius: const BorderRadius.all(Radii.pill),
            child: InkWell(
              borderRadius: const BorderRadius.all(Radii.pill),
              onTap: onChanged == null ? null : () => onChanged!(value),
              child: SizedBox(
                height: 40,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, size: 16, color: selected ? Colors.white : AppColors.inkMuted),
                  const SizedBox(width: 6),
                  Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: selected ? Colors.white : AppColors.inkMuted)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('Photo Visibility', style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: AppColors.ink))),
            Text(public ? 'Shown in cafe gallery' : 'Only you can see it',
                style: const TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
          ]),
          const SizedBox(height: Space.sm),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(color: AppColors.parchment, borderRadius: BorderRadius.all(Radii.pill)),
            child: Row(children: [
              seg(true, 'Public', Icons.public_rounded),
              const SizedBox(width: 4),
              seg(false, 'Private', Icons.lock_outline_rounded),
            ]),
          ),
        ],
      ),
    );
  }
}
