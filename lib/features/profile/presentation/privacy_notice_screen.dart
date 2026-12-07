import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';

/// Privacy notice under the Philippine Data Privacy Act of 2012 (RA 10173).
/// DRAFT wording: have it reviewed before public release.
class PrivacyNoticeScreen extends StatelessWidget {
  const PrivacyNoticeScreen({super.key});

  static const _sections = [
    ('What we collect', 'Your name, email address, sign-in provider, the quest photos you take, your check-ins, ballots, stamps and badges.'),
    (
      'Location',
      'We read your location only while you use the map, check in or complete a quest. A check-in stores which café you visited and when, never a trail of where you have been. Your location is never shown to other users.'
    ),
    ('Photos', 'Quest photos are private unless you choose Public. Public photos appear only in that café’s gallery, without your name. You can make a photo private or delete it at any time.'),
    ('Why', 'To show nearby cafés, verify check-ins and quests, award stamps and XP, and count weekly votes fairly.'),
    ('Your rights', 'You can view and correct your data, and delete your account from Profile › Delete account. Deletion erases your data from our database and storage.'),
    ('Security', 'Data is encrypted in transit (TLS) and at rest by Google Cloud. Rewards and votes are calculated only on our servers.'),
  ];

  @override
  Widget build(BuildContext context) {
    final body = Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy notice')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.xxl),
        itemCount: _sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: Space.lg),
        itemBuilder: (context, i) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${(i + 1).toString().padLeft(2, '0')}.', style: AppTypography.index),
            const SizedBox(height: Space.xxs),
            Text(_sections[i].$1, style: AppTypography.title),
            const SizedBox(height: Space.xxs),
            Text(_sections[i].$2, style: body),
          ],
        ),
      ),
    );
  }
}
