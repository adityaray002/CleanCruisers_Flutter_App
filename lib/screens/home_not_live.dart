import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/api/address_convert.dart';
import '../data/api/models.dart';
import '../data/business_info.dart';
import '../models/address.dart';
import '../models/booking.dart';
import '../providers/api_providers.dart';
import '../widgets/brand_header.dart';
import '../widgets/contact_actions.dart';
import '../widgets/customer_sheets.dart';
import '../widgets/ui.dart';
import 'referral_screen.dart' show referralProvider;

/// Has the customer asked to be told when we launch? (contract §9b)
final launchInterestProvider = FutureProvider.autoDispose<LaunchInterest>(
    (ref) => ref.watch(apiProvider).launchInterest());

/// Home when the car's address is outside the area we serve: say so at
/// once (not after picking a service and a time), offer "Notify me when we
/// launch", another address, and a referral for friends who are in the area.
class NotLiveHome extends ConsumerWidget {
  final SavedAddress address;
  const NotLiveHome({super.key, required this.address});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
              AppSpace.page, top + AppSpace.sm, AppSpace.page, AppSpace.xxl),
          children: [
            const Row(children: [
              Expanded(child: ParkedAtLine(withOverline: true)),
              SizedBox(width: AppSpace.sm),
              CarPill(),
            ]),
            const SizedBox(height: AppSpace.lg),
            _NotHereCard(address: address),
            const SizedBox(height: AppSpace.lg),
            const _ReferCard(),
            const SizedBox(height: AppSpace.sm),
            Center(
              child: TextButton.icon(
                onPressed: () => openWhatsApp(context,
                    message: 'Hi CleanCruisers, when will you start in my area?'),
                icon: const Icon(Icons.chat_outlined, size: 18),
                label: const Text('Questions? Ask us on WhatsApp'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotHereCard extends ConsumerStatefulWidget {
  final SavedAddress address;
  const _NotHereCard({required this.address});

  @override
  ConsumerState<_NotHereCard> createState() => _NotHereCardState();
}

class _NotHereCardState extends ConsumerState<_NotHereCard> {
  bool _sending = false;

  /// Asked in this session (the server's answer comes on the next load).
  LaunchInterest? _done;

  String? get _pincode => pincodeOf(widget.address.address);

  String get _area {
    final a = apiAddressFromLine(widget.address.address, widget.address.pin,
        areaOnly: widget.address.needsDetails);
    return a == null ? '' : splitPincode(a.area).$1;
  }

  Future<void> _notify() async {
    final ll = widget.address.pin?.split(',');
    final lat = ll?.length == 2 ? double.tryParse(ll![0]) : null;
    final lng = ll?.length == 2 ? double.tryParse(ll![1]) : null;
    setState(() => _sending = true);
    try {
      final r = await ref.read(apiProvider).notifyOnLaunch(
          pincode: _pincode, area: _area, lat: lat, lng: lng);
      if (mounted) setState(() => _done = r);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Couldn\'t save that. Check your internet.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = _done ?? ref.watch(launchInterestProvider).valueOrNull;
    // Asked for this place already (or with only a map pin).
    final asked = saved != null &&
        saved.registered &&
        (saved.pincode == null || saved.pincode == _pincode);
    final where = _pincode == null
        ? 'your area'
        : (_area.isEmpty ? _pincode! : '$_area ($_pincode)');

    return Container(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.xl, AppSpace.lg, AppSpace.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primarySoft, AppColors.surface],
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        const Pill('Doorstep car wash · $kCityLabel',
            icon: Icons.bolt_rounded, tone: PillTone.brand),
        const SizedBox(height: AppSpace.lg),
        Semantics(
          header: true,
          child: Text('We\'re not in your area yet',
              textAlign: TextAlign.center, style: AppText.h1),
        ),
        const SizedBox(height: AppSpace.sm),
        Text(
          'We wash cars where they\'re parked, across $kCityLabel. '
          'We\'re growing, and can tell you when we reach you.',
          textAlign: TextAlign.center,
          style: AppText.small.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: AppSpace.lg),
        Image.asset('assets/images/pro_hero.png',
            height: 190,
            fit: BoxFit.contain,
            cacheHeight: 570,
            excludeFromSemantics: true),
        const SizedBox(height: AppSpace.lg),
        if (asked)
          NoticeBox(
            icon: Icons.notifications_active_outlined,
            text: 'You\'re on the list. We\'ll message you on WhatsApp '
                'when we start in $where.',
          )
        else
          PrimaryButton(
            label: 'Notify me when we launch',
            icon: Icons.notifications_none_rounded,
            loading: _sending,
            onPressed: _sending ? null : _notify,
          ),
        const SizedBox(height: AppSpace.sm),
        SecondaryButton(
          label: 'Try another address',
          icon: Icons.edit_location_alt_outlined,
          onPressed: () => showAddressSheet(context, ref),
        ),
      ]),
    );
  }
}

/// Friends in the area: the referral reward comes from the server.
class _ReferCard extends ConsumerWidget {
  const _ReferCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reward = ref.watch(referralProvider).valueOrNull?.rewardEach;
    return AppCard(
      onTap: () => context.push('/referral'),
      child: Row(children: [
        const IconBadge(Icons.card_giftcard_rounded),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Know someone in $kCityLabel?', style: AppText.title),
            const SizedBox(height: 2),
            Text(
                reward == null
                    ? 'Share your code. You both get CleanCredit after '
                        'their first wash.'
                    : 'Share your code. You both get ${rupees(reward)} '
                        'CleanCredit after their first wash.',
                style: AppText.small),
          ]),
        ),
        const SizedBox(width: AppSpace.sm),
        Text('Refer',
            style: AppText.bodyStrong.copyWith(color: AppColors.primary)),
        const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
      ]),
    );
  }
}
