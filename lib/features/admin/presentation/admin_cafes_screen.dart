import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/quest.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../application/admin_service.dart';
import 'admin_home_screen.dart';

class AdminCafesScreen extends ConsumerStatefulWidget {
  const AdminCafesScreen({super.key});

  @override
  ConsumerState<AdminCafesScreen> createState() => _AdminCafesScreenState();
}

class _AdminCafesScreenState extends ConsumerState<AdminCafesScreen> {
  String _q = '';
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final cafes = ref.watch(adminCafesProvider);
    // Active cafés with no opening hours: a to-do list for admins. Each one
    // drops off as soon as its hours are saved.
    final missingHours = (cafes.value ?? const <Cafe>[]).where(_missingHours).length;
    return AdminGate(
      title: 'Cafés',
      fab: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.adminNewCafe),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add café'),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
          child: TextField(
            decoration: const InputDecoration(hintText: 'Search by name or address', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: Space.page, children: [
            for (final f in [
              ('all', 'All'),
              ('hours', cafes.hasValue ? 'Missing hours ($missingHours)' : 'Missing hours'),
              ('inactive', 'Inactive'),
              ('unverified', 'Unverified'),
              ('sample', 'Sample data'),
            ])
              Padding(
                padding: const EdgeInsets.only(right: Space.xs, top: Space.xs),
                child: ChoiceChip(label: Text(f.$2), selected: _filter == f.$1, onSelected: (_) => setState(() => _filter = f.$1)),
              ),
          ]),
        ),
        Expanded(
          child: cafes.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(message: friendlyError(e)),
            data: (all) {
              final list = all.where((c) {
                if (!c.matchesQuery(_q)) return false;
                return switch (_filter) {
                  'hours' => _missingHours(c),
                  'inactive' => !c.isActive,
                  'unverified' => !c.verified,
                  'sample' => c.isSample,
                  _ => true,
                };
              }).toList();
              if (list.isEmpty) {
                return _filter == 'hours' && _q.isEmpty
                    ? const EmptyView(icon: Icons.task_alt_rounded, title: 'Every active café has its hours')
                    : const EmptyView(icon: Icons.storefront_outlined, title: 'No cafés here');
              }
              return ListView.separated(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, i) {
                  final c = list[i];
                  return ListTile(
                    onTap: () => context.push(Routes.adminCafe(c.id)),
                    leading: CafeCover(url: c.coverUrl, storagePath: c.coverPhotoPath, width: 48, height: 48, radius: const BorderRadius.all(Radii.sm), iconSize: 20),
                    title: Row(children: [
                      Flexible(child: Text(c.name, overflow: TextOverflow.ellipsis)),
                      if (c.isSample) const Padding(padding: EdgeInsets.only(left: 6), child: SampleTag()),
                    ]),
                    subtitle: Text(
                      _missingHours(c) && _filter != 'hours' ? '${c.address} · No hours' : c.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: c.verified ? 'Unverify' : 'Verify',
                        icon: Icon(c.verified ? Icons.verified_rounded : Icons.verified_outlined, color: c.verified ? AppColors.sage : AppColors.inkFaint),
                        onPressed: () => ref.read(adminServiceProvider).setCafeFlag(c.id, 'verified', !c.verified),
                      ),
                      Switch(
                        value: c.isActive,
                        onChanged: (v) => ref.read(adminServiceProvider).setCafeFlag(c.id, 'isActive', v),
                      ),
                    ]),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

bool _missingHours(Cafe c) => c.isActive && !c.hasHours;

/// Add or edit a café: details, coordinates, radius, hours, amenities,
/// photos, verification, activation and the active quest.
class AdminCafeFormScreen extends ConsumerStatefulWidget {
  const AdminCafeFormScreen({super.key, this.cafeId});
  final String? cafeId;

  @override
  ConsumerState<AdminCafeFormScreen> createState() => _AdminCafeFormScreenState();
}

class _AdminCafeFormScreenState extends ConsumerState<AdminCafeFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _address = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  late Cafe _cafe;
  bool _loaded = false;
  bool _saving = false;
  bool _uploading = false;

  bool get _isNew => widget.cafeId == null;

  @override
  void dispose() {
    for (final c in [_name, _desc, _address, _lat, _lng]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Cafe? existing) {
    if (_loaded) return;
    _loaded = true;
    _cafe = existing ??
        Cafe(
          id: ref.read(adminServiceProvider).newCafeId(),
          name: '',
          hours: {for (var d = 1; d <= 7; d++) d: const DayHours(8 * 60, 21 * 60)},
          isActive: false,
        );
    _name.text = existing?.name ?? '';
    _desc.text = _cafe.description;
    _address.text = _cafe.address;
    _lat.text = _cafe.lat?.toString() ?? '';
    _lng.text = _cafe.lng?.toString() ?? '';
  }

  String? _coord(String? v, double limit) {
    final d = double.tryParse(v?.trim() ?? '');
    if (d == null || d.abs() > limit) return 'Enter a number between -$limit and $limit';
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final cafe = _cafe.copyWith(
      name: _name.text.trim(),
      description: _desc.text.trim(),
      address: _address.text.trim(),
      lat: double.parse(_lat.text.trim()),
      lng: double.parse(_lng.text.trim()),
    );
    try {
      await ref.read(adminServiceProvider).saveCafe(cafe, isNew: _isNew);
      if (mounted) {
        showSnack(context, 'Café saved.');
        context.pop();
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000);
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final url = await ref.read(adminServiceProvider).uploadCafePhoto(_cafe.id, await file.readAsBytes());
      setState(() => _cafe = _cafe.copyWith(photos: [..._cafe.photos, url]));
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickTime(int day, bool open) async {
    final h = _cafe.hours[day] ?? const DayHours(8 * 60, 21 * 60);
    final current = open ? h.open : h.close;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: (current ~/ 60) % 24, minute: current % 60));
    if (t == null) return;
    final m = t.hour * 60 + t.minute;
    setState(() => _cafe = _cafe.copyWith(hours: {..._cafe.hours, day: open ? DayHours(m, h.close) : DayHours(h.open, m)}));
  }

  @override
  Widget build(BuildContext context) {
    final existing = _isNew ? null : ref.watch(adminCafesProvider).value?.where((c) => c.id == widget.cafeId).firstOrNull;
    if (!_isNew && existing == null) {
      return const AdminGate(title: 'Edit café', child: LoadingView());
    }
    _load(existing);
    final quests = (ref.watch(adminQuestsProvider).value ?? const <Quest>[]).where((q) => q.type == 'single').toList();

    return AdminGate(
      title: _isNew ? 'Add café' : 'Edit café',
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Name'), validator: (v) => (v ?? '').trim().length < 2 ? 'Required' : null),
            const SizedBox(height: Space.sm),
            TextFormField(controller: _desc, decoration: const InputDecoration(labelText: 'Description'), maxLines: 3),
            const SizedBox(height: Space.sm),
            TextFormField(controller: _address, decoration: const InputDecoration(labelText: 'Address (street, area, city)'), validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            const SizedBox(height: Space.sm),
            Row(children: [
              Expanded(child: TextFormField(controller: _lat, decoration: const InputDecoration(labelText: 'Latitude'), keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), validator: (v) => _coord(v, 90))),
              const SizedBox(width: Space.sm),
              Expanded(child: TextFormField(controller: _lng, decoration: const InputDecoration(labelText: 'Longitude'), keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), validator: (v) => _coord(v, 180))),
            ]),
            const SizedBox(height: Space.xs),
            Text('Tip: in Google Maps, long-press the café entrance and copy the coordinates.', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: Space.md),
            Text('Check-in radius: ${_cafe.checkInRadiusM} m'),
            Slider(
              value: _cafe.checkInRadiusM.toDouble(),
              min: 50,
              max: 100,
              divisions: 10,
              label: '${_cafe.checkInRadiusM} m',
              onChanged: (v) => setState(() => _cafe = _cafe.copyWith(checkInRadiusM: v.round())),
            ),
            const SectionHeader('Amenities', padding: EdgeInsets.zero),
            Wrap(spacing: Space.xs, children: [
              for (final a in Amenity.values)
                FilterChip(
                  label: Text(a.label),
                  avatar: Icon(a.icon, size: 16),
                  selected: _cafe.amenities.contains(a),
                  onSelected: (on) => setState(() => _cafe = _cafe.copyWith(amenities: on ? {..._cafe.amenities, a} : ({..._cafe.amenities}..remove(a)))),
                ),
            ]),
            const SizedBox(height: Space.md),
            const SectionHeader('Opening hours (Philippine Time)', padding: EdgeInsets.zero),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Open 24/7'),
              value: _cafe.is24h,
              onChanged: (v) => setState(() => _cafe = _cafe.copyWith(is24h: v)),
            ),
            if (!_cafe.is24h)
              for (var d = 1; d <= 7; d++)
                Row(children: [
                  SizedBox(width: 92, child: Text(Cafe.dayNames[d - 1])),
                  Switch(
                    value: _cafe.hours.containsKey(d),
                    onChanged: (on) => setState(() {
                      final hours = {..._cafe.hours};
                      on ? hours[d] = const DayHours(8 * 60, 21 * 60) : hours.remove(d);
                      _cafe = _cafe.copyWith(hours: hours);
                    }),
                  ),
                  if (_cafe.hours[d] case final h?) ...[
                    TextButton(onPressed: () => _pickTime(d, true), child: Text(DayHours.fmt(h.open))),
                    const Text('–'),
                    TextButton(onPressed: () => _pickTime(d, false), child: Text(DayHours.fmt(h.close))),
                  ] else
                    Text('Closed', style: TextStyle(color: AppColors.inkMuted)),
                ]),
            const SizedBox(height: Space.md),
            const SectionHeader('Photos', padding: EdgeInsets.zero),
            const SizedBox(height: Space.xs),
            SizedBox(
              height: 96,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final url in _cafe.photos)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.xs),
                    child: Stack(children: [
                      CafeCover(url: url, width: 96, height: 96, radius: const BorderRadius.all(Radii.sm)),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: IconButton(
                          tooltip: 'Remove photo',
                          icon: const Icon(Icons.cancel_rounded, color: Colors.white),
                          onPressed: () => setState(() => _cafe = _cafe.copyWith(photos: [..._cafe.photos]..remove(url))),
                        ),
                      ),
                    ]),
                  ),
                InkWell(
                  onTap: _uploading ? null : _addPhoto,
                  child: Container(
                    width: 96,
                    decoration: BoxDecoration(border: Border.all(color: AppColors.latte), borderRadius: const BorderRadius.all(Radii.sm)),
                    child: Center(child: _uploading ? const CircularProgressIndicator() : const Icon(Icons.add_a_photo_outlined)),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: Space.xs),
            Text('The first photo is the cover.', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: Space.md),
            const SectionHeader('Quest and status', padding: EdgeInsets.zero),
            DropdownButtonFormField<String?>(
              initialValue: quests.any((q) => q.id == _cafe.activeQuestId) ? _cafe.activeQuestId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'This week’s quest'),
              items: [
                const DropdownMenuItem(value: null, child: Text('None (assigned at Monday rotation)')),
                for (final q in quests)
                  DropdownMenuItem(value: q.id, child: Text('${q.id} · ${q.title}${q.isActive ? '' : ' (inactive)'}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _cafe = v == null ? _cafe.copyWith(clearQuest: true) : _cafe.copyWith(activeQuestId: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Verified'),
              subtitle: const Text('Amenities and location checked by the team'),
              value: _cafe.verified,
              onChanged: (v) => setState(() => _cafe = _cafe.copyWith(verified: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              subtitle: const Text('Visible in the app and eligible for check-ins'),
              value: _cafe.isActive,
              onChanged: (v) => setState(() => _cafe = _cafe.copyWith(isActive: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sample data'),
              subtitle: const Text('Fictional development café, labelled “SAMPLE” in the app'),
              value: _cafe.isSample,
              onChanged: (v) => setState(() => _cafe = _cafe.copyWith(isSample: v)),
            ),
            const SizedBox(height: Space.lg),
            KqButton(label: 'Save café', icon: Icons.save_outlined, loading: _saving, onPressed: _save),
            const SizedBox(height: Space.xxl),
          ],
        ),
      ),
    );
  }
}
