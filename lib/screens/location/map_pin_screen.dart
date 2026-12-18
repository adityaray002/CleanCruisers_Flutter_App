import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

import '../../core/theme.dart';
import '../../data/api/models.dart' show Coverage;
import '../../data/location/location_services.dart';
import '../../models/address.dart';
import '../../models/booking.dart' show isPincode;
import '../../providers/api_providers.dart';
import '../../providers/app_providers.dart';
import '../../widgets/ui.dart';

/// The map with a pin in the middle: the customer moves the map until the
/// pin is on their parking, sees the area and whether we wash cars there,
/// and confirms. That saves it as Home and sign-up is done.
class MapPinScreen extends ConsumerStatefulWidget {
  final Spot start;
  const MapPinScreen({super.key, required this.start});

  @override
  ConsumerState<MapPinScreen> createState() => _MapPinScreenState();
}

class _MapPinScreenState extends ConsumerState<MapPinScreen> {
  late Spot _spot = widget.start;
  late final _pincode = TextEditingController(text: widget.start.pincode);
  gm.GoogleMapController? _map;
  bool _describing = false, _saving = false, _moving = false;
  int _lookup = 0;

  @override
  void initState() {
    super.initState();
    // Search results come with their area; a GPS fix or the map's start
    // needs one looked up.
    if (widget.start.area.isEmpty) {
      _describe(widget.start.lat, widget.start.lng);
    }
  }

  @override
  void dispose() {
    _pincode.dispose();
    super.dispose();
  }

  Future<void> _describe(double lat, double lng) async {
    final n = ++_lookup;
    setState(() => _describing = true);
    final s = await ref.read(geoProvider).describe(lat, lng);
    if (!mounted || n != _lookup) return;
    setState(() {
      // Keep a pincode the customer typed or chose if the geocoder has none.
      _spot = Spot(lat, lng,
          area: s.area,
          pincode: s.pincode.isNotEmpty ? s.pincode : _pincode.text.trim());
      _pincode.text = _spot.pincode;
      _describing = false;
    });
  }

  Future<void> _toCurrent() async {
    try {
      final s = await ref.read(currentSpotProvider)();
      await _map?.animateCamera(
          gm.CameraUpdate.newLatLngZoom(gm.LatLng(s.lat, s.lng), 18));
      if (_map == null) await _describe(s.lat, s.lng);
    } on LocationUnavailable catch (e) {
      if (mounted) showMessage(context, e.message);
    } catch (_) {
      if (mounted) showMessage(context, 'Couldn\'t find your location.');
    }
  }

  String get _pin => _pincode.text.trim();

  /// "Sector 13, Dwarka 110075": the area and pincode, the flat comes later.
  String get _line {
    final area = _spot.area.trim();
    return area.isEmpty ? _pin : '$area $_pin';
  }

  Future<void> _confirm() async {
    if (_saving || !isPincode(_pin)) return;
    setState(() => _saving = true);
    HapticFeedback.selectionClick();
    final book = ref.read(addressBookProvider);
    final home =
        book.items.where((a) => a.label == AddressLabel.home).firstOrNull;
    // Selecting it fills the profile; the router then moves on to Home.
    await ref.read(addressBookProvider.notifier).save(SavedAddress(
          id: home?.id ?? 'home',
          label: AddressLabel.home,
          address: _line,
          pin: _spot.pin,
          needsDetails: true,
        ));
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final real = ref.watch(realMapProvider);
    final hasPin = isPincode(_pin);
    final coverage = hasPin
        ? ref.watch(coverageProvider(coverageKey(_pin, _spot.pin))).valueOrNull
        : null;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: AppColors.surface,
      resizeToAvoidBottomInset: true,
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: real
                  ? gm.GoogleMap(
                      initialCameraPosition: gm.CameraPosition(
                          target: gm.LatLng(widget.start.lat, widget.start.lng),
                          zoom: 17),
                      myLocationEnabled: false,
                      myLocationButtonEnabled: false,
                      zoomControlsEnabled: false,
                      mapToolbarEnabled: false,
                      compassEnabled: false,
                      onMapCreated: (c) => _map = c,
                      onCameraMoveStarted: () => setState(() => _moving = true),
                      onCameraMove: (p) => _spot = Spot(
                          p.target.latitude, p.target.longitude,
                          area: _spot.area, pincode: _spot.pincode),
                      onCameraIdle: () {
                        setState(() => _moving = false);
                        _describe(_spot.lat, _spot.lng);
                      },
                    )
                  : const _MapStandIn(),
            ),
            // The pin stays in the middle; the map moves under it.
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 44),
                child: _Pin(lifted: _moving),
              ),
            ),
            Positioned(
              top: top + AppSpace.sm,
              left: AppSpace.page,
              right: AppSpace.page,
              child: Row(children: [
                _RoundButton(
                  icon: Icons.arrow_back_rounded,
                  label: 'Back',
                  onTap: () => context.pop(),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Search another place',
                    child: GestureDetector(
                      onTap: () => context.pop(),
                      child: Container(
                        height: 48,
                        padding:
                            const EdgeInsets.symmetric(horizontal: AppSpace.lg),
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
                            child: Text('Search another place',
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
              child: Semantics(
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
                      onTap: _toCurrent,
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
              ),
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
          padding: EdgeInsets.fromLTRB(
              AppSpace.page,
              AppSpace.lg,
              AppSpace.page,
              AppSpace.lg + MediaQuery.paddingOf(context).bottom),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  const Icon(Icons.location_on_rounded,
                      color: AppColors.primary, size: 22),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      _describing
                          ? 'Finding the area…'
                          : (_spot.area.isEmpty
                              ? 'Move the pin to your parking'
                              : _spot.area),
                      style: AppText.h3,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
                const SizedBox(height: AppSpace.md),
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  SizedBox(
                    width: 150,
                    child: Semantics(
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
                          isDense: true,
                          prefixIcon: Icon(Icons.pin_drop_outlined, size: 20),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                      child: _CoverageLine(
                          hasPincode: hasPin,
                          coverage: coverage,
                          checking: _describing)),
                ]),
                const SizedBox(height: AppSpace.lg),
                PrimaryButton(
                  label: 'Confirm location',
                  loading: _saving,
                  onPressed: hasPin && !_describing ? _confirm : null,
                ),
              ]),
        ),
      ]),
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
    if (!hasPincode) {
      return Text('Add the pincode to check the area', style: AppText.small);
    }
    if (checking || coverage == null) {
      return Text('Checking…', style: AppText.small);
    }
    return switch (coverage!) {
      Coverage.covered => const Pill('We wash cars here',
          icon: Icons.check_circle_rounded, tone: PillTone.brand),
      Coverage.notCovered => const Pill('Not in your area yet',
          icon: Icons.info_outline_rounded, tone: PillTone.warning),
      Coverage.unverified =>
        Text('We\'ll confirm this area on WhatsApp', style: AppText.small),
    };
  }
}

/// The pin, with a hint above it; it lifts while the map moves.
class _Pin extends StatelessWidget {
  final bool lifted;
  const _Pin({required this.lifted});

  @override
  Widget build(BuildContext context) => AnimatedSlide(
        offset: Offset(0, lifted ? -0.08 : 0),
        duration: const Duration(milliseconds: 150),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text('Move the map to where your car is parked',
                style: AppText.caption.copyWith(color: Colors.white)),
          ),
          const SizedBox(height: AppSpace.xs),
          const Icon(Icons.location_on_rounded,
              size: 44, color: AppColors.primary),
        ]),
      );
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _RoundButton(
      {required this.icon, required this.label, required this.onTap});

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
