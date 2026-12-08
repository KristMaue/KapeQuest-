import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/models/quest.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/dialog_text_controllers.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../application/admin_service.dart';
import 'admin_home_screen.dart';

class AdminQuestsScreen extends ConsumerWidget {
  const AdminQuestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quests = ref.watch(adminQuestsProvider);
    return AdminGate(
      title: 'Quests',
      fab: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.adminNewQuest),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New quest'),
      ),
      child: quests.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: friendlyError(e)),
        data: (all) {
          if (all.isEmpty) {
            return const EmptyView(icon: Icons.flag_outlined, title: 'No quests', message: 'Run the seed script or add quests here.');
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              for (final cat in QuestCategory.values) ...[
                if (all.any((q) => q.category == cat)) ...[
                  const SizedBox(height: Space.md),
                  SectionHeader('${cat.label} · ${all.where((q) => q.category == cat).length}'),
                  for (final q in all.where((q) => q.category == cat))
                    ListTile(
                      onTap: () => context.push(Routes.adminQuest(q.id)),
                      leading: Icon(cat.icon, color: q.isActive ? AppColors.roast : AppColors.inkFaint),
                      title: Text(q.title, style: TextStyle(color: q.isActive ? null : AppColors.inkFaint)),
                      subtitle: Text([
                        q.id,
                        '+${q.xpReward} XP',
                        if (q.isCombo()) '${q.parts.length} parts',
                        if (q.isTimeBased()) 'time rule',
                        if (!q.isActive && q.inactiveReason != null) q.inactiveReason!,
                      ].join(' · ')),
                      trailing: Switch(value: q.isActive, onChanged: (v) => ref.read(adminServiceProvider).setQuestActive(q.id, v)),
                    ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Create or edit a quest, including combo parts, badge, XP and time rule.
class AdminQuestFormScreen extends ConsumerStatefulWidget {
  const AdminQuestFormScreen({super.key, this.questId});
  final String? questId;

  @override
  ConsumerState<AdminQuestFormScreen> createState() => _AdminQuestFormScreenState();
}

class _AdminQuestFormScreenState extends ConsumerState<AdminQuestFormScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _title = TextEditingController();
  final _instructions = TextEditingController();
  final _xp = TextEditingController();
  final _limit = TextEditingController();
  QuestCategory _category = QuestCategory.photoColor;
  String _type = 'single';
  String _proof = 'photo';
  String? _badgeId;
  bool _active = true;
  List<String> _parts = [];
  Map<String, dynamic> _rule = {};
  bool _loaded = false;
  bool _saving = false;

  bool get _isNew => widget.questId == null;

  @override
  void dispose() {
    for (final c in [_id, _title, _instructions, _xp, _limit]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Quest? q) {
    if (_loaded) return;
    _loaded = true;
    _id.text = q?.id ?? '';
    _title.text = q?.title ?? '';
    _instructions.text = q?.instructions ?? '';
    _xp.text = '${q?.xpReward ?? 50}';
    _limit.text = '${q?.timeLimitMin ?? 30}';
    _category = q?.category ?? QuestCategory.photoColor;
    _type = q?.type ?? 'single';
    _proof = q?.proof ?? 'photo';
    _badgeId = q?.badgeId;
    _active = q?.isActive ?? true;
    _parts = [...?q?.parts];
    _rule = {...?q?.timeRule};
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_type == 'combo' && _parts.length < 2) {
      showSnack(context, 'A combo needs at least two parts.', error: true);
      return;
    }
    setState(() => _saving = true);
    final rule = {for (final e in _rule.entries) if (e.value != null && e.value != false && !(e.value is List && (e.value as List).isEmpty)) e.key: e.value};
    final q = Quest(
      id: _id.text.trim(),
      title: _title.text.trim(),
      instructions: _instructions.text.trim(),
      category: _type == 'combo' ? QuestCategory.combo : _category,
      type: _type,
      parts: _type == 'combo' ? _parts : const [],
      badgeId: _badgeId,
      xpReward: int.parse(_xp.text.trim()),
      timeLimitMin: int.parse(_limit.text.trim()),
      timeRule: rule.isEmpty ? null : rule,
      proof: _proof,
      isActive: _active,
    );
    try {
      await ref.read(adminServiceProvider).saveQuest(q.id, q);
      if (mounted) {
        showSnack(context, 'Quest saved.');
        context.pop();
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _intRule(String key, String label, {int min = 0, int max = 600}) => Padding(
        padding: const EdgeInsets.only(bottom: Space.xs),
        child: TextFormField(
          initialValue: _rule[key]?.toString() ?? '',
          decoration: InputDecoration(labelText: label, helperText: 'Leave empty for no limit'),
          keyboardType: TextInputType.number,
          validator: (v) {
            if ((v ?? '').trim().isEmpty) return null;
            final n = int.tryParse(v!.trim());
            return n == null || n < min || n > max ? 'Enter $min to $max' : null;
          },
          onChanged: (v) => _rule[key] = int.tryParse(v.trim()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(adminQuestsProvider).value;
    final existing = _isNew ? null : all?.where((q) => q.id == widget.questId).firstOrNull;
    if (!_isNew && existing == null) return const AdminGate(title: 'Edit quest', child: LoadingView());
    _load(existing);
    final singles = (all ?? const <Quest>[]).where((q) => q.type == 'single').toList();
    final badges = ref.watch(adminBadgesProvider).value ?? const <BadgeDef>[];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final weekdays = ((_rule['weekdays'] as List?) ?? const []).whereType<num>().map((n) => n.toInt()).toSet();

    return AdminGate(
      title: _isNew ? 'New quest' : 'Edit quest',
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            TextFormField(
              controller: _id,
              enabled: _isNew,
              decoration: const InputDecoration(labelText: 'Quest id (e.g. pc11)'),
              validator: (v) => RegExp(r'^[a-z0-9_]{3,40}$').hasMatch((v ?? '').trim()) ? null : 'Lowercase letters, numbers and _ (3-40)',
            ),
            const SizedBox(height: Space.sm),
            TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'Title'), validator: (v) => (v ?? '').trim().length < 3 ? 'Required' : null),
            const SizedBox(height: Space.sm),
            TextFormField(controller: _instructions, decoration: const InputDecoration(labelText: 'Instructions shown to explorers'), maxLines: 3),
            const SizedBox(height: Space.sm),
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'single', label: Text('Single')), ButtonSegment(value: 'combo', label: Text('Combo'))],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: Space.sm),
            if (_type == 'single')
              DropdownButtonFormField<QuestCategory>(
                initialValue: _category == QuestCategory.combo ? QuestCategory.photoColor : _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [for (final c in QuestCategory.values.where((c) => c != QuestCategory.combo)) DropdownMenuItem(value: c, child: Text(c.label))],
                onChanged: (v) => setState(() => _category = v!),
              )
            else ...[
              Text('Parts (completed in the same week)', style: AppTypography.overline.copyWith(color: AppColors.inkMuted)),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final q in singles)
                  FilterChip(
                    label: Text(q.id),
                    tooltip: q.title,
                    selected: _parts.contains(q.id),
                    onSelected: (on) => setState(() => on ? _parts.add(q.id) : _parts.remove(q.id)),
                  ),
              ]),
            ],
            const SizedBox(height: Space.sm),
            DropdownButtonFormField<String?>(
              initialValue: badges.any((b) => b.id == _badgeId) ? _badgeId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Badge awarded'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No badge')),
                for (final b in badges) DropdownMenuItem(value: b.id, child: Text('${b.name} (${b.rarity})')),
              ],
              onChanged: (v) => setState(() => _badgeId = v),
            ),
            const SizedBox(height: Space.sm),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _xp,
                  decoration: const InputDecoration(labelText: 'XP reward'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return n != null && n >= 0 && n <= 1000 ? null : '0-1000';
                  },
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: TextFormField(
                  controller: _limit,
                  decoration: const InputDecoration(labelText: 'Time limit (min)'),
                  keyboardType: TextInputType.number,
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) >= 5 && (int.tryParse(v ?? '') ?? 0) <= 180 ? null : '5-180',
                ),
              ),
            ]),
            const SizedBox(height: Space.xs),
            Text('SDD defaults: 50 XP for a quest, 100 XP for a combo; return visits always give 30 XP.', style: Theme.of(context).textTheme.bodySmall),
            if (_type == 'single') ...[
              const SizedBox(height: Space.sm),
              DropdownButtonFormField<String>(
                initialValue: _proof,
                decoration: const InputDecoration(labelText: 'Proof required'),
                items: const [
                  DropdownMenuItem(value: 'photo', child: Text('In-app photo')),
                  DropdownMenuItem(value: 'photo_note', child: Text('In-app photo + short note')),
                ],
                onChanged: (v) => setState(() => _proof = v!),
              ),
              const SizedBox(height: Space.md),
              const SectionHeader('Time / visit rule (optional)', padding: EdgeInsets.zero),
              _intRule('beforeHour', 'Check-in before hour (PHT, 1-23)', min: 1, max: 23),
              _intRule('afterHour', 'Check-in at/after hour (PHT, 0-23)', max: 23),
              _intRule('minStayMinutes', 'Minimum stay after check-in (minutes)', min: 1),
              _intRule('minCafesToday', 'Different cafés checked in today', min: 2, max: 10),
              _intRule('returnWithinDays', 'Return visit within N days', min: 1, max: 60),
              Text('Allowed days', style: Theme.of(context).textTheme.bodySmall),
              Wrap(spacing: 6, children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text(days[d - 1]),
                    selected: weekdays.contains(d),
                    onSelected: (on) => setState(() {
                      final s = {...weekdays};
                      on ? s.add(d) : s.remove(d);
                      _rule['weekdays'] = (s.toList()..sort());
                    }),
                  ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('First explorer to check in today'),
                value: _rule['firstCheckInToday'] == true,
                onChanged: (v) => setState(() => _rule['firstCheckInToday'] = v),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              subtitle: const Text('Inactive quests are skipped by the Monday rotation'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: Space.lg),
            KqButton(label: 'Save quest', icon: Icons.save_outlined, loading: _saving, onPressed: _save),
            const SizedBox(height: Space.xxl),
          ],
        ),
      ),
    );
  }
}

class AdminBadgesScreen extends ConsumerWidget {
  const AdminBadgesScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, BadgeDef? b) async {
    var rarity = b?.rarity ?? 'common';
    var icon = b?.icon.isNotEmpty == true ? b!.icon : 'star';
    final saved = await showDialog<BadgeDef>(
      context: context,
      builder: (d) => DialogTextControllers(
        initialTexts: [b?.id ?? '', b?.name ?? '', b?.description ?? ''],
        builder: (d, ctrl) {
          final [id, name, desc] = ctrl;
          return StatefulBuilder(
            builder: (d, setState) => AlertDialog(
              title: Text(b == null ? 'New badge' : 'Edit badge', style: AppTypography.title),
              content: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(controller: id, enabled: b == null, decoration: const InputDecoration(labelText: 'Badge id (e.g. latte_lover)')),
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
                  TextField(controller: desc, decoration: const InputDecoration(labelText: 'Description'), maxLines: 2),
                  DropdownButtonFormField<String>(
                    initialValue: rarity,
                    decoration: const InputDecoration(labelText: 'Rarity'),
                    items: const [DropdownMenuItem(value: 'common', child: Text('Common')), DropdownMenuItem(value: 'rare', child: Text('Rare'))],
                    onChanged: (v) => setState(() => rarity = v!),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: BadgeIcon.iconKeys.contains(icon) ? icon : 'star',
                    decoration: const InputDecoration(labelText: 'Icon'),
                    items: [for (final k in BadgeIcon.iconKeys) DropdownMenuItem(value: k, child: Text(k))],
                    onChanged: (v) => setState(() => icon = v!),
                  ),
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
                TextButton(
                  onPressed: () {
                    if (!RegExp(r'^[a-z0-9_]{3,40}$').hasMatch(id.text.trim()) || name.text.trim().isEmpty) return;
                    Navigator.pop(d, BadgeDef(id: id.text.trim(), name: name.text.trim(), description: desc.text.trim(), rarity: rarity, icon: icon));
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (saved == null || !context.mounted) return;
    try {
      await ref.read(adminServiceProvider).saveBadge(saved.id, saved);
      if (context.mounted) showSnack(context, 'Badge saved.');
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badges = ref.watch(adminBadgesProvider);
    return AdminGate(
      title: 'Badges',
      fab: FloatingActionButton.extended(onPressed: () => _edit(context, ref, null), icon: const Icon(Icons.add_rounded), label: const Text('New badge')),
      child: badges.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: friendlyError(e)),
        data: (list) => ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            for (final b in list)
              ListTile(
                leading: BadgeIcon(badge: b, size: 40),
                title: Text(b.name),
                subtitle: Text('${b.id} · ${b.rarity} · ${b.description}', maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _edit(context, ref, b),
              ),
          ],
        ),
      ),
    );
  }
}
