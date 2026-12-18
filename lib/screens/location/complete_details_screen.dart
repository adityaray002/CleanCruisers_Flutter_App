import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/location/location_services.dart';
import '../../models/address.dart';
import '../../models/booking.dart' show composeAddress;
import '../../providers/app_providers.dart';
import '../../widgets/ui.dart';

/// After "Confirm location": the flat, the building, where the car stands
/// and a name for the address. Saving opens Home.
class CompleteDetailsScreen extends ConsumerStatefulWidget {
  final Spot spot;

  /// Adding another address: a new entry (never replaces a saved one),
  /// named by the first label not taken yet; saving pops with true.
  final bool adding;
  const CompleteDetailsScreen(
      {super.key, required this.spot, this.adding = false});

  @override
  ConsumerState<CompleteDetailsScreen> createState() =>
      _CompleteDetailsScreenState();
}

/// Where the car stands → the note the expert reads.
const _parkingTypes = [
  ('Basement', Icons.garage_outlined, 'Basement Covered'),
  ('Covered / stilt', Icons.roofing_rounded, 'Stilt Covered'),
  ('Open', Icons.wb_sunny_outlined, 'Open Driveway'),
];

class _CompleteDetailsScreenState extends ConsumerState<CompleteDetailsScreen> {
  final _flat = TextEditingController();
  late final _building = TextEditingController(text: widget.spot.name);
  final _spotNote = TextEditingController();
  int _parking = 0;
  late AddressLabel _label = _firstFreeLabel();
  bool _saving = false;

  @override
  void dispose() {
    _flat.dispose();
    _building.dispose();
    _spotNote.dispose();
    super.dispose();
  }

  bool get _valid => _flat.text.trim().isNotEmpty;

  AddressLabel _firstFreeLabel() {
    if (!widget.adding) return AddressLabel.home;
    final taken = {
      for (final a in ref.read(addressBookProvider).items) a.label
    };
    return AddressLabel.values.firstWhere((l) => !taken.contains(l),
        orElse: () => AddressLabel.other);
  }

  String get _area {
    final s = widget.spot;
    if (s.area.trim().length >= 3) return s.area.trim();
    return s.full.trim().isNotEmpty ? s.full.trim() : s.pincode;
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    HapticFeedback.selectionClick();
    final note = _spotNote.text.trim();
    final base = _parkingTypes[_parking].$3;
    final line = composeAddress({
      'flat': _flat.text,
      'building': _building.text,
      'area': _area,
      'pincode': widget.spot.pincode,
      'parking': note.isEmpty ? base : '$base · $note',
    });
    final book = ref.read(addressBookProvider);
    final same = widget.adding
        ? null
        : book.items.where((a) => a.label == _label).firstOrNull;
    // Selecting it fills the profile. Sign-up: the router then moves on to
    // Home. Adding: back to the map, which closes too.
    await ref.read(addressBookProvider.notifier).save(SavedAddress(
          id: same?.id ??
              (widget.adding
                  ? DateTime.now().microsecondsSinceEpoch.toString()
                  : _label.name),
          label: _label,
          address: line,
          pin: widget.spot.pin,
        ));
    if (!mounted) return;
    setState(() => _saving = false);
    if (widget.adding) context.pop(true);
  }

  Widget _field(TextEditingController c, String label,
          {String? hint, bool autofocus = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.md),
        child: Semantics(
          label: label,
          textField: true,
          child: TextField(
            controller: c,
            autofocus: autofocus,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: label, hintText: hint),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.spot;
    final full = s.full.isNotEmpty ? s.full : '$_area ${s.pincode}'.trim();
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        leading: IconButton(
          tooltip: 'Back to the map',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Complete details', style: AppText.h3),
          Text('So our expert finds your car', style: AppText.small),
        ]),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.page, AppSpace.md, AppSpace.page, AppSpace.section),
        children: [
          _field(_flat, 'Flat no. / Floor no.',
              hint: 'e.g. B-104, 1st floor', autofocus: true),
          _field(_building, 'Building / society name',
              hint: 'e.g. Durga Pooja Apartments'),
          // The area comes from the map; the pencil goes back to it.
          Semantics(
            button: true,
            label: 'Area: $full. Change on the map',
            child: InkWell(
              onTap: () => context.pop(),
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Area'),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(full, style: AppText.body)),
                      const SizedBox(width: AppSpace.sm),
                      const Icon(Icons.edit_outlined,
                          size: 20, color: AppColors.primary),
                    ]),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          Text('Where is the car parked?', style: AppText.smallStrong),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            for (var i = 0; i < _parkingTypes.length; i++)
              _Choice(
                icon: _parkingTypes[i].$2,
                label: _parkingTypes[i].$1,
                selected: _parking == i,
                onTap: () => setState(() => _parking = i),
              ),
          ]),
          const SizedBox(height: AppSpace.md),
          _field(_spotNote, 'Pillar / bay no. (optional)',
              hint: 'e.g. B2, pillar 14'),
          const SizedBox(height: AppSpace.sm),
          Text('Save as', style: AppText.smallStrong),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            for (final l in AddressLabel.values)
              _Choice(
                icon: addressLabelIcons[l]!,
                label: addressLabelNames[l]!,
                selected: _label == l,
                onTap: () => setState(() => _label = l),
              ),
          ]),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: PrimaryButton(
          label: 'Confirm details',
          loading: _saving,
          onPressed: _valid ? _save : null,
        ),
      ),
    );
  }
}

/// One of a few (parking type, address name): dark when chosen.
class _Choice extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Choice(
      {required this.icon,
      required this.label,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) => ChoiceChip(
        avatar: Icon(icon,
            size: 18, color: selected ? Colors.white : AppColors.textMuted),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: AppColors.ink,
        backgroundColor: AppColors.surface,
        side: BorderSide(color: selected ? AppColors.ink : AppColors.border),
        labelStyle: AppText.smallStrong
            .copyWith(color: selected ? Colors.white : AppColors.text),
        onSelected: (_) {
          HapticFeedback.selectionClick();
          onTap();
        },
      );
}
