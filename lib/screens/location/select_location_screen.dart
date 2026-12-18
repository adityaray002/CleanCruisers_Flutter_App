import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/location/location_services.dart';
import '../../models/booking.dart' show isPincode;
import '../../providers/app_providers.dart';
import '../../widgets/ui.dart';

/// Sign-up, after the name: where the car is parked. Search a society or
/// area, use the phone's location, or move a pin on the map. The flat and
/// parking come later, before the first booking.
class SelectLocationScreen extends ConsumerStatefulWidget {
  const SelectLocationScreen({super.key});

  @override
  ConsumerState<SelectLocationScreen> createState() =>
      _SelectLocationScreenState();
}

/// Delhi (Connaught Place): where "Locate on map" starts without a fix.
const kMapStart = Spot(28.6315, 77.2167);

class _SelectLocationScreenState extends ConsumerState<SelectLocationScreen> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<PlaceHit> _hits = const [];
  bool _searching = false, _busy = false;
  String? _searchError;

  @override
  void initState() {
    super.initState();
    // A customer on a new phone: their saved addresses come back from the
    // server; once one is selected the router moves on by itself.
    ref.read(addressBookProvider.notifier).restoreFromServer();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  String get _q => _query.text.trim();

  void _onChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    final q = _q;
    if (q.length < 3 || isPincode(q)) {
      setState(() => _hits = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final search = ref.read(placeSearchProvider);
    if (!search.available) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final hits = await search.search(q);
      if (mounted && q == _q) setState(() => _hits = hits);
    } catch (_) {
      if (mounted) {
        setState(() => _searchError =
            'Search isn\'t working right now. Try your pincode instead.');
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _run(Future<Spot?> Function() find,
      {String failed =
          'Couldn\'t find that place. Try another search.'}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final spot = await find();
      if (!mounted) return;
      if (spot == null) {
        showMessage(context, failed);
        return;
      }
      FocusScope.of(context).unfocus();
      context.push('/login/map', extra: spot);
    } on LocationUnavailable catch (e) {
      if (mounted) showMessage(context, e.message);
    } catch (_) {
      if (mounted) showMessage(context, failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _current() => _run(() => ref.read(currentSpotProvider)(),
      failed: 'Couldn\'t find your location. Search for it instead.');

  void _onMap() => _run(() async => kMapStart);

  void _pick(PlaceHit h) =>
      _run(() => ref.read(placeSearchProvider).spotOf(h.id));

  void _pincode(String pin) => _run(() async =>
      await ref.read(geoProvider).ofPincode(pin) ??
      // The map still opens (near Delhi) with the pincode kept.
      Spot(kMapStart.lat, kMapStart.lng, pincode: pin));

  @override
  Widget build(BuildContext context) {
    final searchable = ref.watch(placeSearchProvider).available;
    final q = _q;
    // Android back opens the name step too (the router opened this screen
    // with nothing behind it).
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) context.go('/login/name');
        },
        child: Scaffold(
          backgroundColor: AppColors.surface,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            leading: IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_rounded),
              // The name step is filled in already; it opens with what was saved.
              onPressed: () => context.go('/login/name'),
            ),
            centerTitle: true,
            title: Text('Select location', style: AppText.h3),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.page, AppSpace.sm, AppSpace.page, AppSpace.section),
            children: [
              Text('Where is your car parked?', style: AppText.h2),
              const SizedBox(height: AppSpace.xs),
              Text('We\'ll check that we wash cars there.',
                  style: AppText.small),
              const SizedBox(height: AppSpace.lg),
              Semantics(
                label: searchable ? 'Search an area or address' : 'Pincode',
                textField: true,
                child: TextField(
                  controller: _query,
                  onChanged: _onChanged,
                  textInputAction: TextInputAction.search,
                  keyboardType:
                      searchable ? TextInputType.text : TextInputType.number,
                  onSubmitted: (v) {
                    if (isPincode(v.trim())) _pincode(v.trim());
                  },
                  decoration: InputDecoration(
                    hintText: searchable
                        ? 'Search society, area or pincode'
                        : 'Enter your 6-digit pincode',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: q.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _query.clear();
                              _onChanged('');
                            },
                          ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                Expanded(
                  child: _Action(
                    icon: Icons.my_location_rounded,
                    label: 'Current location',
                    onTap: _busy ? null : _current,
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: _Action(
                    icon: Icons.map_outlined,
                    label: 'Locate on map',
                    onTap: _busy ? null : _onMap,
                  ),
                ),
              ]),
              if (_busy) ...[
                const SizedBox(height: AppSpace.lg),
                const Center(child: CircularProgressIndicator()),
              ],
              const SizedBox(height: AppSpace.lg),
              const Divider(height: 1),
              const SizedBox(height: AppSpace.lg),
              if (isPincode(q))
                _HitRow(
                  icon: Icons.pin_drop_outlined,
                  title: 'Use pincode $q',
                  subtitle: 'Then move the pin to your parking',
                  onTap: () => _pincode(q),
                )
              else if (_searchError != null)
                NoticeBox(
                    icon: Icons.info_outline_rounded,
                    text: _searchError!,
                    warning: true)
              else if (_hits.isNotEmpty) ...[
                Text('Search results', style: AppText.caption),
                const SizedBox(height: AppSpace.sm),
                for (final h in _hits)
                  _HitRow(
                    icon: Icons.location_on_outlined,
                    title: h.title,
                    subtitle: h.subtitle,
                    onTap: () => _pick(h),
                  ),
              ] else if (_searching)
                const Center(
                    child: Padding(
                  padding: EdgeInsets.all(AppSpace.lg),
                  child: CircularProgressIndicator(),
                ))
              else if (q.length >= 3 && !searchable)
                Text('Type your 6-digit pincode, or use your current location.',
                    style: AppText.small),
              const SizedBox(height: AppSpace.xl),
              Center(
                child: TextButton(
                  // Look at services and prices first; booking asks for the
                  // address if it's still missing.
                  onPressed: _busy
                      ? null
                      : () => ref.read(setupSkippedProvider.notifier).skip(),
                  child: const Text('Skip, just browsing'),
                ),
              ),
            ],
          ),
        ));
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _Action({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: AppCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md, vertical: AppSpace.md),
          child: Row(children: [
            Icon(icon, color: AppColors.primary, size: 22),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(label,
                  style:
                      AppText.smallStrong.copyWith(color: AppColors.primaryDk)),
            ),
          ]),
        ),
      );
}

class _HitRow extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _HitRow(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$title, $subtitle',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBadge(icon),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.bodyStrong),
                      if (subtitle.isNotEmpty)
                        Text(subtitle, style: AppText.small),
                    ]),
              ),
            ]),
          ),
        ),
      );
}
