import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/kq_svg.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/haptics.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/wordmark.dart';
import '../application/onboarding_controller.dart';

class _Page {
  const _Page(this.title, this.body, this.art, this.semantics);
  final String title;
  final String body;
  final String art;
  final String semantics;
}

// Copy and artwork from the Figma onboarding frames (24:1350, 24:1429, 24:1456).
const _pages = [
  _Page(
    'Find Your Vibe',
    'Discover specialty coffee shops tailored to your mood and needs.',
    'assets/figma/onboarding_vibe.png',
    'Illustration of enjoying iced coffee with headphones',
  ),
  _Page(
    'Spot the Best',
    'Cast your weekly vote and help crown the ultimate coffee destination.',
    'assets/figma/onboarding_best.png',
    'Illustration of crowned coffee cup and weekly vote',
  ),
  _Page(
    'Sip & Stash',
    'Build your stash of badges and rewards as you explore the coffee scene.',
    'assets/figma/onboarding_collect.png',
    'Illustration of a stash of café stamps and a reward badge',
  ),
];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  bool get _isLast => _index == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish() => ref.read(onboardingSeenProvider.notifier).complete();

  void _next() {
    if (_isLast) {
      Haptics.success();
      _finish();
    } else {
      _controller.nextPage(duration: Motion.slow, curve: Motion.curve);
    }
  }

  void _goTo(int i) => _controller.animateToPage(i, duration: Motion.slow, curve: Motion.curve);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.cream,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, Space.xl, Space.md, Space.xl),
            child: Column(
              children: [
                const BrandMark(logoSize: 36, gap: 10, accentRing: true),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _pages.length,
                    onPageChanged: (i) {
                      Haptics.tap();
                      setState(() => _index = i);
                    },
                    itemBuilder: (context, i) => _PageBody(page: _pages[i]),
                  ),
                ),
                _Dots(count: _pages.length, index: _index, onTap: _goTo),
                const SizedBox(height: Space.xxl),
                KqButton(
                  label: _isLast ? 'Get Started' : 'Next',
                  onPressed: _next,
                  trailing: KqSvg('assets/figma/arrow_right.svg', width: 18, height: 18, colorFilter: AppColors.isDark ? const ColorFilter.mode(AppColors.peach, BlendMode.srcIn) : null),
                ),
                const SizedBox(height: Space.xs),
                TextButton(
                  onPressed: _finish,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.inkMuted,
                    minimumSize: const Size(56, Space.touch),
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 0.1),
                  ),
                  child: const Text('Skip'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.page});
  final _Page page;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Illustration card: white, 20px radius, caramel border + soft peach halo.
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.caramel.withValues(alpha: 0.5)),
                boxShadow: const [
                  BoxShadow(color: Color(0x80FFDBC9), spreadRadius: 4),
                  BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1)),
                ],
              ),
              padding: const EdgeInsets.all(1),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: SizedBox(
                  height: 288,
                  width: double.infinity,
                  child: Image.asset(page.art, fit: BoxFit.cover, semanticLabel: page.semantics),
                ),
              ),
            ),
            const SizedBox(height: Space.xl),
            Text(
              page.title,
              textAlign: TextAlign.center,
              style: AppTypography.display.copyWith(fontSize: 28, height: 34 / 28, letterSpacing: -0.25),
            ),
            const SizedBox(height: Space.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                page.body,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 21 / 14, color: AppColors.inkMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index, required this.onTap});
  final int count;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == index;
        return Semantics(
          button: true,
          selected: active,
          label: 'Step ${i + 1}: ${_pages[i].title}',
          child: GestureDetector(
            onTap: () => onTap(i),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: AnimatedContainer(
                duration: Motion.base,
                curve: Motion.curve,
                width: active ? 28 : 10,
                height: 10,
                decoration: BoxDecoration(
                  color: active ? AppColors.caramel : AppColors.latte,
                  borderRadius: const BorderRadius.all(Radii.pill),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
