import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/services/providers.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/week.dart';
import '../../../shared/models/community.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../application/admin_service.dart';
import 'admin_home_screen.dart';

/// All weekly results, announced or not (admins can read pending ones).
final _allResultsProvider = StreamProvider.autoDispose<List<WeeklyResult>>((ref) => ref
    .watch(firestoreProvider)
    .collection('weeklyResults')
    .orderBy('weekId', descending: true)
    .limit(12)
    .snapshots()
    .map((s) => s.docs.map(WeeklyResult.fromDoc).toList()));

/// CSV exports, café import, weekly results review and manual job runs.
class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen> {
  String? _busy;

  Future<void> _run(String key, Future<String?> Function() task) async {
    setState(() => _busy = key);
    try {
      final msg = await task();
      if (mounted && msg != null) showSnack(context, msg);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<String?> _export(String type) async {
    final r = await ref.read(adminServiceProvider).export(type);
    await SharePlus.instance.share(ShareParams(
      subject: r.filename,
      files: [XFile.fromData(utf8.encode(r.csv), mimeType: 'text/csv', name: r.filename)],
      fileNameOverrides: [r.filename],
    ));
    return 'Exported ${r.count} row(s).';
  }

  Future<String?> _import() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['csv']);
    if (picked.isEmpty) return null;
    final file = picked.single;
    final bytes = await file.readAsBytes();
    if (!mounted) return null;
    final ok = await confirm(
      context,
      title: 'Import ${file.name}?',
      message: 'Rows are validated on the server. Cafés with a matching id are updated; others are created as unverified.',
      confirmLabel: 'Import',
    );
    if (!ok) return null;
    final n = await ref.read(adminServiceProvider).importCafes(utf8.decode(bytes, allowMalformed: false));
    return 'Imported $n café(s).';
  }

  Future<String?> _job(String job, String title, String message) async {
    final ok = await confirm(context, title: title, message: message, confirmLabel: 'Run');
    if (!ok) return null;
    return ref.read(adminServiceProvider).runJob(job);
  }

  Widget _action(String key, IconData icon, String title, String subtitle, Future<String?> Function() task) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: _busy == key
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.chevron_right),
        onTap: _busy != null ? null : () => _run(key, task),
      );

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(_allResultsProvider);
    final now = DateTime.now();
    return AdminGate(
      title: 'Reports & jobs',
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const SectionHeader('Export CSV'),
          _action('cafes', Icons.storefront_outlined, 'Cafés', 'All cafés with verification and visit counts', () => _export('cafes')),
          _action('weekly', Icons.emoji_events_outlined, 'Weekly results', 'Winners and top 10 per week', () => _export('weekly')),
          _action('moderation', Icons.shield_outlined, 'Moderation', 'Reports and admin actions', () => _export('moderation')),
          _action('summary', Icons.insights_outlined, 'Usage summary', 'Users, check-ins, quests and votes', () => _export('summary')),
          const SectionHeader('Import'),
          _action('import', Icons.upload_file_outlined, 'Import cafés from CSV',
              'Required: name,address,lat,lng. Optional: id,description,amenities,hours,checkInRadiusM,photoUrl', _import),
          const SectionHeader('Scheduled jobs (run manually)'),
          _action('rotate', Icons.autorenew, 'Rotate weekly quests', 'Normally Monday 12:00 AM PHT',
              () => _job('rotateQuests', 'Rotate quests now?', 'Every active café gets a new quest for ${PhWeek.weekId(now)}. Explorers’ in-progress quests for the old quest stay valid until they expire.')),
          _action('close', Icons.lock_clock_outlined, 'Close this week’s voting', 'Normally Sunday 11:59 PM PHT',
              () => _job('closeWeek', 'Close voting early?', 'This computes the result for ${PhWeek.weekId(now)} from the ballots cast so far. Only do this for testing.')),
          _action('announce', Icons.campaign_outlined, 'Announce last week’s winner', 'Normally Monday 8:00 AM PHT',
              () => _job('announcePrevious', 'Announce ${PhWeek.previousWeekId(now)}?', 'Sets Café of the Week and notifies explorers who opted in.')),
          const SectionHeader('Weekly results'),
          results.when(
            loading: () => const Padding(padding: EdgeInsets.all(Space.lg), child: LinearProgressIndicator()),
            error: (e, _) => InlineNotice(message: friendlyError(e)),
            data: (list) => list.isEmpty
                ? const Padding(padding: Space.page, child: Text('No weeks have closed yet.'))
                : Column(children: [
                    for (final r in list)
                      ExpansionTile(
                        title: Text('${r.weekId} · ${r.winnerName ?? 'No votes'}'),
                        subtitle: Text(r.announced ? 'Announced' : 'Closed, not announced'),
                        children: [
                          for (final (i, e) in r.top10.indexed)
                            ListTile(
                              dense: true,
                              leading: Text('#${i + 1}'),
                              title: Text(e.cafeName),
                              trailing: Text('${e.points} pts · ${e.voterCount} voters'),
                            ),
                        ],
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}
