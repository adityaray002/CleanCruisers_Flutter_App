import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

import '../../core/theme.dart';
import '../../data/api/models.dart' show Coverage;
import '../../data/location/location_services.dart';
import '../../models/booking.dart' show isPincode;
import '../../providers/api_providers.dart';
import '../../providers/app_providers.dart';
import '../../widgets/ui.dart';

/// Delhi (Connaught Place): where the map starts without a location.
const kMapStart = Spot(28.6315, 77.2167);

/// Close enough to place the pin on the right gate.
const kPinZoom = 16.0;

/// Sign-up, after the name: a map with a pin in the middle. The customer
/// searches or moves the map until the pin is on their parking, sees the
/// place and whether we wash cars there, and confirms. The flat, building
/// and parking come on the next screen.
class MapPinScreen extends ConsumerStatefulWidget {
  /// Where to start; null: the phone's location (or Delhi without it).
  final Spot? start;

  /// Adding another address after sign-up (from the address sheet or the
  /// Addresses page): back returns where the customer came from, there's
  /// no "skip", and saving comes back here and closes the map too.
  final bool adding;

  /// Adding from "Use my current location": say so if it can't be found.
  final bool locate;
  const MapPinScreen(
      {super.key, this.start, this.adding = false, this.locate = false});

  @override
  ConsumerState<MapPinScreen> createState() => _MapPinScreenState();
}

class _MapPinScreenState extends ConsumerState<MapPinScreen> {
  late Spot _spot = widget.start ?? kMapStart;
  late double _zoom = widget.start == null ? 11 : 17;

  /// A place picked in search: its name stays while the pin stays near it.
  Spot? _picked;
  late final _pincode = TextEditingController(text: _spot.pincode);
  gm.GoogleMapController? _map;
  bool _describing = false, _moving = false;
  int _lookup = 0;

  @override
  void initState() {
    super.initState();
    // A customer on a new phone: their saved addresses come back from the
    // server; once one is selected the router moves on by itself.
    if (!widget.adding) {
      ref.read(addressBookProvider.notifier).restoreFromServer();
    }
    if (widget.start == null) {
      // Like the big apps: start where the phone is, if it may say.
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _toCurrent(quiet: !widget.locate));
    } else if (widget.start!.full.isEmpty && widget.start!.area.isEmpty) {
      _describe(_spot.lat, _spot.lng);
    } else {
      _picked = widget.start;
    }
  }

  @override
  void dispose() {
    _pincode.dispose();
    super.dispose();
  }

  bool get _realMap => ref.read(realMapProvider);

  Future<void> _describe(double lat, double lng) async {
    final n = ++_lookup;
    setState(() => _describing = true);
    final s = await ref.read(geoProvider).describe(lat, lng);
    if (!mounted || n != _lookup) return;
    setState(() {
      // Keep a pincode the customer typed if the geocoder has none.
      _spot = Spot(lat, lng,
          area: s.area,
          pincode: s.pincode.isNotEmpty ? s.pincode : _pincode.text.trim(),
          full: s.full);
      _pincode.text = _spot.pincode;
      _describing = false;
    });
  }

  /// The map stopped: keep a searched place while the pin is on it,
  /// otherwise look the new point up.
  void _settled(double lat, double lng) {
    final p = _picked;
    if (p != null && p.metresTo(Spot(lat, lng)) < 40) {
      setState(() => _spot = p.copyWith(lat: lat, lng: lng));
      return;
    }
    _picked = null;
    _describe(lat, lng);
  }

  Future<void> _goTo(Spot s, {double zoom = 17}) async {
    final known = s.area.isNotEmpty || s.full.isNotEmpty;
    final map = _map;
    if (map != null && _realMap) {
      _picked = known ? s : null;
      setState(() {
        _spot = s;
        _pincode.text = s.pincode;
      });
      await map.animateCamera(
          gm.CameraUpdate.newLatLngZoom(gm.LatLng(s.lat, s.lng), zoom));
      return;
    }
    // No real map (tests, no key): the point is taken as it is.
    setState(() {
      _zoom = zoom;
      _spot = s;
      _pincode.text = s.pincode;
    });
    if (known) {
      _picked = s;
    } else {
      await _describe(s.lat, s.lng);
    }
  }

  Future<void> _toCurrent({bool quiet = false}) async {
    try {
      final s = await ref.read(currentSpotProvider)();
      if (mounted) await _goTo(s, zoom: 18);
    } on LocationUnavailable catch (e) {
      if (mounted && !quiet) showMessage(context, e.message);
    } catch (_) {
      if (mounted && !quiet) {
        showMessage(context, 'Couldn\'t find your location. Search instead.');
      }
    }
  }

  Future<void> _search() async {
    final s = await context
        .push<Spot>(widget.adding ? '/address/new/search' : '/login/search');
    if (s != null && mounted) await _goTo(s);
  }

  String get _pin => _pincode.text.trim();
  bool get _zoomedIn => !_realMap || _zoom >= kPinZoom;

  Future<void> _confirm() async {
    if (!isPincode(_pin) || _describing || !_zoomedIn) return;
    HapticFeedback.selectionClick();
    final saved = await context.push<bool>(
        widget.adding ? '/address/new/details' : '/login/details',
        extra: Spot(_spot.lat, _spot.lng,
            area: _spot.area,
            pincode: _pin,
            name: _spot.name,
            full: _spot.full));
    // Adding: the new address is saved and selected; back to where we were.
    if (saved == true && widget.adding && mounted) context.pop();
  }

  void _back() => widget.adding ? context.pop() : context.go('/login/name');

  @override
  Widget build(BuildContext context) {
    final real = ref.watch(realMapProvider);
    final hasPin = isPincode(_pin);
    final coverage = hasPin
        ? ref.watch(coverageProvider(coverageKey(_pin, _spot.pin))).valueOrNull
        : null;
    final top = MediaQuery.paddingOf(context).top;
    final title = _describing
        ? 'Finding the place…'
        : _spot.name.isNotEmpty
            ? _spot.name
            : _spot.area.isNotEmpty
                ? _spot.area
                : 'Move the pin to your parking';
    final subtitle = _describing
        ? ''
        : _spot.full.isNotEmpty
            ? _spot.full
            : (_spot.name.isNotEmpty ? _spot.area : '');
    return PopScope(
      canPop: widget.adding,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: Column(children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: real
                    ? gm.GoogleMap(
                        initialCameraPosition: gm.CameraPosition(
                            target: gm.LatLng(_spot.lat, _spot.lng),
                            zoom: _zoom),
                        myLocationEnabled: false,
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        mapToolbarEnabled: false,
                        compassEnabled: false,
                        onMapCreated: (c) => _map = c,
                        onCameraMoveStarted: () =>
                            setState(() => _moving = true),
                        onCameraMove: (p) {
                          _zoom = p.zoom;
                          _spot = _spot.copyWith(
                              lat: p.target.latitude, lng: p.target.longitude);
                        },
                        onCameraIdle: () {
                          setState(() => _moving = false);
                          _settled(_spot.lat, _spot.lng);
                        },
                      )
                    : const _MapStandIn(),
              ),
              // The pin stays in the middle; the map moves under it.
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 44),
                  child: _Pin(
                      lifted: _moving,
                      label: !_moving && _spot.name.isNotEmpty
                          ? _spot.name
                          : 'Move the pin to your exact parking'),
                ),
              ),
              Positioned(
                top: top + AppSpace.sm,
                left: AppSpace.page,
                right: AppSpace.page,
                child: Row(children: [
                  _RoundButton(
                    label: 'Back',
                    onTap: _back,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Search an area or address',
                      child: GestureDetector(
                        onTap: _search,
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.lg),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            boxShadow: AppShadow.card,
                          ),
                          child: Row(children: [
                            const Icon(Icons.search_rounded,
                                color: AppColors.textSubtle, size: 20),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Text('Search society, area or pincode',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.small),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
              Positioned(
                right: AppSpace.page,
                bottom: AppSpace.lg,
                child: _CurrentLocationChip(onTap: _toCurrent),
              ),
            ]),
          ),
          Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              boxShadow: AppShadow.raised,
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
            ),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_zoomedIn)
                    Container(
                      color: AppColors.warningSoft,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.page, vertical: AppSpace.sm),
                      child: Text(
                        'Zoom in to place the pin on your parking',
                        textAlign: TextAlign.center,
                        style:
                            AppText.caption.copyWith(color: AppColors.warning),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                        AppSpace.page,
                        AppSpace.lg,
                        AppSpace.page,
                        AppSpace.sm + MediaQuery.paddingOf(context).bottom),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Icon(Icons.location_on_rounded,
                                      color: AppColors.primary, size: 22),
                                ),
                                const SizedBox(width: AppSpace.sm),
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(title,
                                            style: AppText.h3,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis),
                                        if (subtitle.isNotEmpty)
                                          Text(subtitle,
                                              style: AppText.small,
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis),
                                      ]),
                                ),
                              ]),
                          const SizedBox(height: AppSpace.md),
                          // Only when the map couldn't tell the pincode.
                          if (!_describing && !isPincode(_spot.pincode)) ...[
                            Semantics(
                              label: 'Pincode',
                              textField: true,
                              child: TextField(
                                controller: _pincode,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Pincode',
                                  hintText: '6 digits, e.g. 110058',
                                  isDense: true,
                                  prefixIcon:
                                      Icon(Icons.pin_drop_outlined, size: 20),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpace.sm),
                          ],
                          _CoverageLine(
                              hasPincode: hasPin,
                              coverage: coverage,
                              checking: _describing),
                          const SizedBox(height: AppSpace.md),
                          PrimaryButton(
                            label: 'Confirm location',
                            onPressed: hasPin && !_describing && _zoomedIn
                                ? _confirm
                                : null,
                          ),
                          if (!widget.adding)
                            TextButton(
                              // Look at services and prices first; booking
                              // asks for the address if it's still missing.
                              onPressed: () => ref
                                  .read(setupSkippedProvider.notifier)
                                  .skip(),
                              child: const Text('Skip, just browsing'),
                            ),
                        ]),
                  ),
                ]),
          ),
        ]),
      ),
    );
  }
}

class _CoverageLine extends StatelessWidget {
  final bool hasPincode, checking;
  final Coverage? coverage;
  const _CoverageLine(
      {required this.hasPincode,
      required this.coverage,
      required this.checking});

  @override
  Widget build(BuildContext context) {
    if (!hasPincode || checking) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: switch (coverage) {
        null => Text('Checking the area…', style: AppText.small),
        Coverage.covered => const Pill('We wash cars here',
            icon: Icons.check_circle_rounded, tone: PillTone.brand),
        Coverage.notCovered => const Pill('Not in your area yet',
            icon: Icons.info_outline_rounded, tone: PillTone.warning),
        Coverage.unverified =>
          Text('We\'ll confirm this area on WhatsApp', style: AppText.small),
      },
    );
  }
}

/// The pin, with its label above it; it lifts while the map moves.
class _Pin extends StatelessWidget {
  final bool lifted;
  final String label;
  const _Pin({required this.lifted, required this.label});

  @override
  Widget build(BuildContext context) => AnimatedSlide(
        offset: Offset(0, lifted ? -0.08 : 0),
        duration: const Duration(milliseconds: 150),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md, vertical: AppSpace.sm),
              decoration: BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(color: Colors.white)),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          const Icon(Icons.location_on_rounded,
              size: 44, color: AppColors.primary),
        ]),
      );
}

class _CurrentLocationChip extends StatelessWidget {
  final VoidCallback onTap;
  const _CurrentLocationChip({required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Go to my current location',
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            boxShadow: AppShadow.card,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.lg, vertical: AppSpace.md),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.my_location_rounded,
                      color: AppColors.primary, size: 18),
                  const SizedBox(width: AppSpace.sm),
                  Text('Current location',
                      style: AppText.smallStrong
                          .copyWith(color: AppColors.primaryDk)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _RoundButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _RoundButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
            boxShadow: AppShadow.card,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(Icons.arrow_back_rounded, color: AppColors.text)),
            ),
          ),
        ),
      );
}

/// Drawn instead of the Google map in tests and builds without a key.
class _MapStandIn extends StatelessWidget {
  const _MapStandIn();

  @override
  Widget build(BuildContext context) => Container(
        color: AppColors.surfaceAlt,
        child: CustomPaint(painter: _StreetsPainter()),
      );
}

class _StreetsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final road = Paint()
      ..color = AppColors.surface
      ..strokeWidth = 14;
    for (var y = 60.0; y < size.height; y += 140) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 20), road);
    }
    for (var x = 40.0; x < size.width; x += 120) {
      canvas.drawLine(Offset(x, 0), Offset(x - 10, size.height), road);
    }
  }

  @override
  bool shouldRepaint(_StreetsPainter oldDelegate) => false;
}
