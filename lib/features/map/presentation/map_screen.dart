import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../shared/widgets/kq_svg.dart';
import '../../../core/config/env.dart';
import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/directions.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/week.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/filter_chip_bar.dart';
import '../../../shared/widgets/state_views.dart';
import '../../checkin/check_in_service.dart';
import '../../discovery/application/cafe_service.dart';
import '../../discovery/application/location_service.dart';
import '../../explore/presentation/widgets/cafe_card.dart';
import '../../passport/application/passport_services.dart';
import '../../quests/application/quest_service.dart';
import 'widgets/map_pins.dart';

/// Cebu City centre, used until the user's location is known.
const _cebu = LatLng(10.3157, 123.8854);

/// Map tiles come from MapTiler when MAPTILER_KEY is set (free plan, no card).
/// Without a key they come from OpenStreetMap's own servers, whose usage
/// policy (operations.osmfoundation.org/policies/tiles) only allows light use
/// such as development.
const _useMapTiler = Env.maptilerKey != '';

/// Tile URL for the current theme. "{r}" becomes "@2x" on high-density
/// screens, so MapTiler sends sharp tiles.
String _tileUrl({required bool dark}) {
  if (!_useMapTiler) return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  final style = dark && Env.maptilerDarkStyle != '' ? Env.maptilerDarkStyle : Env.maptilerStyle;
  return 'https://api.maptiler.com/maps/${Uri.encodeComponent(style)}/256/{z}/{x}/{y}{r}.png'
      '?key=${Uri.encodeQueryComponent(Env.maptilerKey)}';
}

class SelectedCafe extends Notifier<String?> {
  @override
  String? build() => null;
  void select(String? id) => state = id;
}

final selectedMapCafeProvider = NotifierProvider<SelectedCafe, String?>(SelectedCafe.new);

/// Tab 2: café map (SDD MapScreen), laid out per Figma "Map — Cebu Cafe Explorer".
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> with TickerProviderStateMixin {
  final _map = MapController();
  final _sheet = DraggableScrollableController();
  bool _mapReady = false;
  AnimationController? _flight;

  @override
  void dispose() {
    _flight?.dispose();
    _map.dispose();
    _sheet.dispose();
    super.dispose();
  }

  /// Glides the camera to [target] (and [zoom], if given).
  void _flyTo(LatLng target, {double? zoom}) {
    if (!_mapReady) return;
    final from = _map.camera;
    final lat = Tween(begin: from.center.latitude, end: target.latitude);
    final lng = Tween(begin: from.center.longitude, end: target.longitude);
    final z = Tween(begin: from.zoom, end: zoom ?? from.zoom);
    _flight?.dispose();
    final flight = _flight = AnimationController(vsync: this, duration: Motion.slow);
    final t = CurvedAnimation(parent: flight, curve: Motion.curve);
    flight.addListener(() => _map.move(LatLng(lat.evaluate(t), lng.evaluate(t)), z.evaluate(t)));
    flight.forward();
  }

  Future<void> _recenter() async {
    Haptics.tap();
    var loc = ref.read(userLocationProvider).value;
    if (loc == null) {
      final access = await ref.read(userLocationProvider.notifier).enable();
      if (!mounted) return;
      if (access != LocationAccess.granted) {
        showSnack(context, 'Allow location access to centre the map on you.', error: true);
        if (access == LocationAccess.deniedForever || access == LocationAccess.serviceOff) {
          await ref.read(locationServiceProvider).openSettings(access);
        }
        return;
      }
      loc = ref.read(userLocationProvider).value;
    } else {
      await ref.read(userLocationProvider.notifier).refresh();
      loc = ref.read(userLocationProvider).value ?? loc;
    }
    if (loc == null || !mounted) return;
    _flyTo(LatLng(loc.lat, loc.lng), zoom: 15);
  }

  void _select(Cafe cafe, {bool moveCamera = true}) {
    Haptics.tap();
    ref.read(selectedMapCafeProvider.notifier).select(cafe.id);
    if (moveCamera && cafe.hasLocation) _flyTo(LatLng(cafe.lat!, cafe.lng!));
  }

  void _openFilters() {
    Haptics.tap();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SearchFilterSheet(onPick: (cafe) {
        Navigator.of(context).pop();
        _select(cafe);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cafes = ref.watch(mapCafesProvider);
    final stamps = ref.watch(myStampsProvider).value ?? const <String, Stamp>{};
    final location = ref.watch(userLocationProvider).value;
    final selectedId = ref.watch(selectedMapCafeProvider);
    final list = cafes.value ?? const <CafeView>[];
    final selected = list.where((v) => v.cafe.id == selectedId).firstOrNull;
    final filtering = ref.watch(amenityFiltersProvider).isNotEmpty || ref.watch(mapQueryProvider).trim().isNotEmpty;
    // The selected pin goes last so it draws on top.
    final mapped = list.where((v) => v.cafe.hasLocation).toList()
      ..sort((a, b) => (a.cafe.id == selectedId ? 1 : 0) - (b.cafe.id == selectedId ? 1 : 0));

    return Scaffold(
      body: Column(
        children: [
          _Header(onLocate: _recenter, onFilter: _openFilters, filtering: filtering),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: location == null ? _cebu : LatLng(location.lat, location.lng),
                      initialZoom: 14,
                      minZoom: 5,
                      maxZoom: 19,
                      backgroundColor: AppColors.foam,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                      onMapReady: () => _mapReady = true,
                      onTap: (_, _) => ref.read(selectedMapCafeProvider.notifier).select(null),
                    ),
                    children: [
                      TileLayer(
                        // Keyed by URL so switching theme loads the other style's tiles.
                        key: ValueKey(_tileUrl(dark: AppColors.isDark)),
                        urlTemplate: _tileUrl(dark: AppColors.isDark),
                        userAgentPackageName: 'com.kapequest.kapequest',
                        retinaMode: _useMapTiler && RetinaMode.isHighDensity(context),
                        maxZoom: 19,
                      ),
                      MarkerLayer(markers: [
                        if (location != null)
                          Marker(point: LatLng(location.lat, location.lng), width: 36, height: 36, child: const MyLocationDot()),
                        for (final v in mapped)
                          Marker(
                            point: LatLng(v.cafe.lat!, v.cafe.lng!),
                            width: mapPinBoxWidth,
                            height: mapPinBoxHeight,
                            child: MapPin(
                              name: v.cafe.name,
                              state: stamps[v.cafe.id]?.state,
                              selected: v.cafe.id == selectedId,
                              onTap: () => _select(v.cafe, moveCamera: false),
                            ),
                          ),
                      ]),
                    ],
                  ),
                ),
                const Positioned(left: 12, right: 12, top: 12, child: _Legend()),
                const Positioned(right: 12, top: 62, child: _Attribution()),
                // MapTiler's free plan requires its logo, linked to maptiler.com.
                if (_useMapTiler) const Positioned(left: 12, top: 62, child: _MapTilerLogo()),
                if (selected != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 16,
                    child: _SelectedCafeCard(view: selected, stamp: stamps[selected.cafe.id]),
                  )
                else
                  DraggableScrollableSheet(
                    controller: _sheet,
                    initialChildSize: 0.16,
                    minChildSize: 0.10,
                    maxChildSize: 0.80,
                    snap: true,
                    snapSizes: const [0.16, 0.45],
                    builder: (context, scroll) => DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                        border: Border(top: BorderSide(color: AppColors.latte)),
                        boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 15, offset: Offset(0, -4))],
                      ),
                      // The list rows paint their tap ripple on the nearest Material, which
                      // must sit inside this coloured box or the box hides it.
                      child: Material(
                        type: MaterialType.transparency,
                        child: cafes.when(
                          loading: () => ListView(controller: scroll, children: const [_Handle(), LoadingView()]),
                          error: (e, _) => ListView(controller: scroll, children: [const _Handle(), ErrorView(message: friendlyError(e))]),
                          data: (views) => _CafeList(views: views, scroll: scroll, stamps: stamps, onSelect: _select),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Figma "Clean Map Header": title, hint and the round GPS button. The
/// search/filter button keeps the SDD's map search and amenity filters.
class _Header extends StatelessWidget {
  const _Header({required this.onLocate, required this.onFilter, required this.filtering});
  final VoidCallback onLocate;
  final VoidCallback onFilter;
  final bool filtering;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.latte)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, 12, Space.md, 13),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Cebu Cafe Map', style: TextStyle(fontSize: 20, height: 26 / 20, letterSpacing: -0.1, fontWeight: FontWeight.w700, color: AppColors.ink)),
                    Text('Tap a pin to inspect or check in', style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
                  ],
                ),
              ),
              _RoundButton(
                tooltip: filtering ? 'Search and filters (active)' : 'Search and filters',
                onTap: onFilter,
                badge: filtering,
                child: Icon(Icons.tune_rounded, size: 20, color: AppColors.roast),
              ),
              const SizedBox(width: Space.xs),
              _RoundButton(
                tooltip: 'Center on my GPS location',
                onTap: onLocate,
                child: KqSvg('assets/figma/locate.svg', width: 20, height: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.tooltip, required this.onTap, required this.child, this.badge = false, this.bordered = true});
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;
  final bool badge;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: AppColors.parchment,
          shape: CircleBorder(side: bordered ? BorderSide(color: AppColors.latte) : BorderSide.none),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  child,
                  if (badge)
                    Positioned(
                      right: 9,
                      top: 9,
                      child: Container(width: 8, height: 8, decoration: BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Figma "Stamp Status Legend Pill".
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.ink)),
        ]);
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(Radii.pill),
        border: Border.all(color: AppColors.latte),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 1, offset: Offset(0, 1))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          item(pinStyle(StampState.gold).bg, 'Gold Stamp'),
          item(pinStyle(StampState.visit).bg, 'Visited'),
          item(pinStyle(null).bg, 'Not Visited'),
        ],
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: Space.sm),
          width: 40,
          height: 4,
          decoration: BoxDecoration(color: AppColors.latte, borderRadius: BorderRadius.all(Radii.pill)),
        ),
      );
}

String _stampLabel(StampState? s) => switch (s) {
      StampState.gold => 'Gold Stamp',
      StampState.visit => 'Visited Stamp',
      null => 'Not Visited',
    };

/// "Velez St · 350 m · Open · 8 AM – 10 PM".
String _mapMeta(CafeView v) {
  final cafe = v.cafe;
  final today = cafe.hours[PhWeek.toPht(DateTime.now()).weekday];
  return [
    cafe.rating?.short,
    cafeArea(cafe.address),
    if (v.distanceM != null) Geo.formatDistance(v.distanceM!),
    if (cafe.hasHours) cafe.statusAt(DateTime.now()).isOpen ? 'Open' : 'Closed',
    if (cafe.hasHours) cafe.is24h ? '24 hours' : (today == null ? 'Closed today' : '$today'),
  ].whereType<String>().join(' · ');
}

class _CafeList extends StatelessWidget {
  const _CafeList({required this.views, required this.scroll, required this.stamps, required this.onSelect});
  final List<CafeView> views;
  final ScrollController scroll;
  final Map<String, Stamp> stamps;
  final void Function(Cafe) onSelect;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.only(bottom: Space.xl),
      children: [
        const _Handle(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Text(
            '${views.length} café${views.length == 1 ? '' : 's'} on the map',
            style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: AppColors.ink),
          ),
        ),
        const SizedBox(height: Space.xs),
        if (views.isEmpty)
          const EmptyView(icon: Icons.search_off_rounded, title: 'No cafés match', message: 'Try another search or remove a filter.'),
        for (final v in views)
          ListTile(
            onTap: () => onSelect(v.cafe),
            contentPadding: const EdgeInsets.symmetric(horizontal: Space.md),
            leading: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: pinStyle(stamps[v.cafe.id]?.state).bg, shape: BoxShape.circle),
            ),
            minLeadingWidth: 12,
            title: Row(children: [
              Flexible(
                child: Text(v.cafe.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink)),
              ),
              if (v.cafe.verified) ...[const SizedBox(width: 4), const VerifiedMark(size: 14)],
              if (v.cafe.isSample) ...[const SizedBox(width: 6), const SampleTag()],
            ]),
            subtitle: Text(_mapMeta(v), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
            trailing: KqSvg('assets/figma/chevron_right.svg', width: 18, height: 18),
          ),
      ],
    );
  }
}

/// Figma "Aside - Selected cafe details": stamp state, name, meta line,
/// open-details button and Check In / Quest / Route actions.
class _SelectedCafeCard extends ConsumerWidget {
  const _SelectedCafeCard({required this.view, this.stamp});
  final CafeView view;
  final Stamp? stamp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cafe = view.cafe;
    final hasQuest = cafe.activeQuestId != null;
    final checkedIn = ref.watch(checkedInTodayProvider(cafe.id)).value ?? false;
    final session = ref.watch(activeQuestProvider);
    final questRunning = session != null && session.cafeId == cafe.id && !session.expired;
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.latte),
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 15, spreadRadius: -3, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x1A000000), blurRadius: 6, spreadRadius: -4, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Text(_stampLabel(stamp?.state),
                            style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.roast)),
                        if (cafe.isSample) ...[const SizedBox(width: 6), const SampleTag()],
                      ]),
                      const SizedBox(height: 3),
                      Row(children: [
                        Flexible(
                          child: Text(cafe.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: AppColors.ink)),
                        ),
                        if (cafe.verified) ...[const SizedBox(width: 4), const VerifiedMark()],
                      ]),
                      Text(_mapMeta(view),
                          maxLines: 2,
                          style: TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Space.xs),
              Column(
                children: [
                  _RoundButton(
                    tooltip: 'Open full cafe details',
                    bordered: false,
                    onTap: () => context.push(Routes.cafe(cafe.id)),
                    child: KqSvg('assets/figma/expand.svg', width: 20, height: 20),
                  ),
                  const SizedBox(height: 4),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, size: 18, color: AppColors.inkMuted),
                    onPressed: () => ref.read(selectedMapCafeProvider.notifier).select(null),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _ActionPill(
                  label: checkedIn ? 'Checked in' : 'Check In',
                  icon: 'assets/figma/checkin.svg',
                  dark: !checkedIn,
                  // GPS check-in is verified on the café page.
                  onTap: () => context.push(Routes.cafe(cafe.id)),
                ),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: _ActionPill(
                  label: 'Quest',
                  icon: 'assets/figma/camera.svg',
                  // The camera only works for a running quest; otherwise the café
                  // page shows the quest rules and the Start Quest button.
                  onTap: hasQuest
                      ? () => context.push(questRunning ? Routes.questCamera(cafe.id) : Routes.cafe(cafe.id))
                      : null,
                  disabledHint: 'No quest this week',
                ),
              ),
              const SizedBox(width: Space.xs),
              _ActionPill(
                label: 'Route',
                icon: 'assets/figma/route.svg',
                wide: true,
                onTap: cafe.hasLocation
                    ? () async {
                        if (!await openDirections(cafe) && context.mounted) {
                          showSnack(context, 'Couldn’t open a maps app.', error: true);
                        }
                      }
                    : null,
                disabledHint: 'No location listed',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.label, required this.icon, required this.onTap, this.dark = false, this.wide = false, this.disabledHint});
  final String label;
  final String icon;
  final VoidCallback? onTap;
  final bool dark;
  final bool wide;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final pill = Material(
      color: dark ? AppColors.roast : AppColors.parchment,
      shape: StadiumBorder(side: dark ? BorderSide.none : BorderSide(color: AppColors.latte)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled
            ? () {
                Haptics.tap();
                onTap!();
              }
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 26 : 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Light pills tint the icon ink so the white check-in pin stays visible.
                KqSvg(icon,
                    width: 16, height: 16, colorFilter: dark ? null : ColorFilter.mode(AppColors.ink, BlendMode.srcIn)),
                const SizedBox(width: 4),
                Text(label,
                    style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        letterSpacing: 0.1,
                        fontWeight: FontWeight.w500,
                        color: dark ? Colors.white : AppColors.ink)),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: enabled ? label : '$label, ${disabledHint ?? 'unavailable'}',
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: enabled || disabledHint == null ? pill : Tooltip(message: disabledHint!, child: pill),
      ),
    );
  }
}

/// Map search + amenity filters (from the SDD), in a sheet so the map stays clean.
class _SearchFilterSheet extends ConsumerStatefulWidget {
  const _SearchFilterSheet({required this.onPick});
  final void Function(Cafe) onPick;

  @override
  ConsumerState<_SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends ConsumerState<_SearchFilterSheet> {
  late final _search = TextEditingController(text: ref.read(mapQueryProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final views = ref.watch(mapCafesProvider).value ?? const <CafeView>[];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: Text('Search & filter', style: AppTypography.title.copyWith(fontFamily: AppTypography.sans, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: TextField(
                controller: _search,
                autofocus: false,
                textInputAction: TextInputAction.search,
                onChanged: (v) {
                  ref.read(mapQueryProvider.notifier).set(v);
                  setState(() {});
                },
                onSubmitted: (_) {
                  final first = ref.read(mapCafesProvider).value?.firstOrNull;
                  if (first != null) widget.onPick(first.cafe);
                },
                decoration: InputDecoration(
                  hintText: 'Search cafes, Lahug, IT Park...',
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(left: 15, right: 8),
                    child: KqSvg('assets/figma/search.svg', width: 19, height: 19),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _search.clear();
                            ref.read(mapQueryProvider.notifier).set('');
                            setState(() {});
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            const FilterChipBar(padding: EdgeInsets.symmetric(horizontal: Space.md)),
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.roast,
                  minimumSize: const Size.fromHeight(50),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Show ${views.length} café${views.length == 1 ? '' : 's'}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Map credits required by the tile licences: "© MapTiler" (when MapTiler
/// serves the tiles) and "© OpenStreetMap contributors", each linking to its
/// copyright page. The bottom of the map is covered by the café sheet, so
/// they sit at the top.
class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 10, color: AppColors.inkMuted);
    Widget link(String text, String url) => Semantics(
          link: true,
          label: 'Map data $text',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => launchUrl(Uri.parse(url)),
            child: Text(text, style: style),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: AppColors.surface.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(4)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (_useMapTiler) ...[
          link('© MapTiler', 'https://www.maptiler.com/copyright/'),
          const SizedBox(width: 4),
        ],
        link('© OpenStreetMap contributors', 'https://www.openstreetmap.org/copyright'),
      ]),
    );
  }
}

/// MapTiler's logo, linking to maptiler.com (required on the free plan).
/// Loaded from MapTiler; shows the name as text if the logo can't load.
class _MapTilerLogo extends StatelessWidget {
  const _MapTilerLogo();

  @override
  Widget build(BuildContext context) {
    final fallback = Text('MapTiler', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.inkMuted));
    return Semantics(
      link: true,
      label: 'MapTiler',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => launchUrl(Uri.parse('https://www.maptiler.com/')),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(4)),
          child: SvgPicture.network(
            'https://api.maptiler.com/resources/logo.svg',
            height: 18,
            placeholderBuilder: (_) => fallback,
            errorBuilder: (_, _, _) => fallback,
          ),
        ),
      ),
    );
  }
}
