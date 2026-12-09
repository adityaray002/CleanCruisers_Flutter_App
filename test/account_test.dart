// CleanCredit, offers, referral, monthly plans, saved addresses and live
// prices, on the test-build server (contract §4, §7–§9; owner rules J4, J5).

import 'package:cleancruisers_app/core/format.dart';
import 'package:cleancruisers_app/core/pricing.dart';
import 'package:cleancruisers_app/data/api/fake/fake_api.dart';
import 'package:cleancruisers_app/data/api/models.dart';
import 'package:cleancruisers_app/models/address.dart';
import 'package:cleancruisers_app/models/service.dart';
import 'package:cleancruisers_app/providers/api_providers.dart';
import 'package:cleancruisers_app/providers/app_providers.dart';
import 'package:cleancruisers_app/screens/booking/booking_flow_screen.dart';
import 'package:cleancruisers_app/screens/delete_account_screen.dart';
import 'package:cleancruisers_app/screens/plans_screen.dart';
import 'package:cleancruisers_app/screens/referral_screen.dart';
import 'package:cleancruisers_app/screens/wallet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'fixtures.dart';
import 'layout_test.dart' show pumpAt;

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

const hatch = ApiCar(CarType.hatchback, 'White Swift');
final tomorrow = addDays(dateOnly(DateTime.now()), 1);

/// A Complete Care plan whose first visit is done.
Future<Plan> activePlan(FakeApi api) async {
  final a = await api.addAddress(const ApiAddress(
      flat: 'B-12', building: 'Pocket 3', area: 'Janakpuri', pincode: '110058'));
  final r = await api.buyPlan(
      clientRef: 'PL-T', planId: 'monthly-3', car: hatch, addressId: a.id!,
      firstVisit: SlotPick(tomorrow, 9 * 60));
  api.adminConfirm(r.booking.ref);
  api.adminOnTheWay(r.booking.ref);
  api.adminStart(r.booking.ref);
  api.adminComplete(r.booking.ref);
  return (await api.plans()).single;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Offers tab: credit, expiry, history and coupons from the server', (t) async {
    final api = fixtureApi();
    await fixtureBooking(api, Fx.completed); // ₹649 → 5% = ₹32 back
    await pumpAt(t, const WalletScreen(),
        textScale: 1.0, saved: profile, overrides: fakeOverrides(api));
    await settle(t);
    expect(find.text('₹32'), findsWidgets);
    expect(find.textContaining('expires on'), findsOneWidget);
    expect(find.text('Cashback'), findsOneWidget);
    expect(find.text('FIRST50'), findsOneWidget);
    expect(find.text('Invite a friend, both get ₹100'), findsOneWidget);
  });

  testWidgets('Referral: your code, and a friend\'s code before the first booking', (t) async {
    final api = fixtureApi();
    api.signIn('9000000001');
    final friendCode = (await api.me()).referralCode;
    api.signIn('9876543210');
    await pumpAt(t, const ReferralScreen(),
        textScale: 1.0, saved: profile, overrides: fakeOverrides(api));
    await settle(t);
    final myCode = (await api.me()).referralCode;
    expect(find.text(myCode), findsOneWidget);

    // Tapping the code copies just the code.
    String? copied;
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await t.tap(find.text(myCode));
    await settle(t);
    expect(copied, myCode);
    expect(find.text('Code copied'), findsOneWidget);

    // WhatsApp opens with the whole invite typed, for any contact.
    final launcher = _FakeLauncher(opens: true);
    UrlLauncherPlatform.instance = launcher;
    await t.tap(find.text('Invite on WhatsApp'));
    await settle(t);
    final opened = Uri.parse(launcher.urls.single);
    expect(opened.host, 'wa.me');
    expect(opened.path, '/');
    expect(opened.queryParameters['text'],
        contains('Enter my code $myCode when you sign up'));

    // Without WhatsApp, the whole invite is copied instead.
    UrlLauncherPlatform.instance = _FakeLauncher(opens: false);
    await t.tap(find.text('Invite on WhatsApp'));
    await settle(t);
    expect(copied, contains('Enter my code $myCode when you sign up'));
    expect(find.textContaining('The message is copied'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'NOPE123');
    await t.tap(find.text('Add'));
    await settle(t);
    expect(find.text('This referral code is not valid.'), findsOneWidget);

    await t.enterText(find.byType(TextField), friendCode);
    await t.tap(find.text('Add'));
    await settle(t);
    expect(find.textContaining('Code added'), findsOneWidget);
    // Added once: the box goes away.
    expect(find.text("Got a friend's code?"), findsNothing);
  });

  Future<void> toReview(WidgetTester t) async {
    await t.tap(find.text('Continue').last);
    await settle(t);
    await t.tap(find.text('Tmrw'));
    await settle(t);
    await t.tap(find.text('11:30 AM'));
    await settle(t);
    await t.tap(find.text('Continue').last);
    await settle(t);
  }

  testWidgets("Review step: a friend's code before the first wash", (t) async {
    final api = fixtureApi();
    api.signIn('9000000001');
    final friendCode = (await api.me()).referralCode;
    api.signIn('9876543210');
    await pumpAt(t, const BookingFlowScreen(serviceId: 'wash-full'),
        textScale: 1.0, saved: profile, overrides: fakeOverrides(api));
    await settle(t);
    await toReview(t);
    await t.tap(find.text("Friend's code?"));
    await settle(t);
    await t.enterText(find.byType(TextField), friendCode);
    await t.tap(find.text('Add'));
    await settle(t);
    expect(find.textContaining('Code added'), findsOneWidget);
    expect(find.text("Friend's code?"), findsNothing);
  });

  testWidgets("Review step: no friend's code after the first wash", (t) async {
    final api = fixtureApi();
    await fixtureBooking(api, Fx.completed);
    await pumpAt(t, const BookingFlowScreen(serviceId: 'wash-full'),
        textScale: 1.0, saved: profile, overrides: fakeOverrides(api));
    await settle(t);
    await toReview(t);
    expect(find.text('Add coupon'), findsOneWidget);
    expect(find.text("Friend's code?"), findsNothing);
  });

  testWidgets('Delete account: refused with a booking coming up', (t) async {
    final api = fixtureApi();
    await fixtureBooking(api, Fx.confirmed);
    await pumpAt(t, const DeleteAccountScreen(),
        textScale: 1.0, saved: profile, overrides: fakeOverrides(api));
    await settle(t);
    expect(find.textContaining('You have a booking coming up'), findsOneWidget);
    await t.tap(find.text('Delete my account'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.textContaining('Cancel it first'), findsWidgets);
    expect(await api.addresses(), isNotEmpty); // nothing was deleted
  });

  testWidgets('Delete account: deletes, forgets the phone copy and logs out', (t) async {
    final api = fixtureApi();
    await fixtureBooking(api, Fx.completed);
    late ProviderContainer c;
    await pumpAt(t, Consumer(builder: (ctx, ref, _) {
      c = ProviderScope.containerOf(ctx);
      return const DeleteAccountScreen();
    }), textScale: 1.0, saved: {
      ...profile,
      'addresses_v1': '{"items":[{"id":"home","label":"home","address":"B-12, Pocket 3, Janakpuri"}],"selectedId":"home"}',
    }, overrides: fakeOverrides(api));
    await settle(t);
    expect(find.textContaining('CleanCredit (₹'), findsOneWidget);
    await t.tap(find.text('Delete my account'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(c.read(authServiceProvider).signedIn, isFalse);
    expect(c.read(addressBookProvider).items, isEmpty);
    expect(c.read(profileProvider).name, '');
    api.signIn('9876543210');
    expect(await api.bookings(upcoming: false), isEmpty);
  });

  testWidgets('My plans: visits and "Book next visit"', (t) async {
    final api = fixtureApi();
    await activePlan(api);
    await pumpAt(t, const PlansScreen(),
        textScale: 1.0, saved: profile, overrides: fakeOverrides(api));
    await settle(t);
    expect(find.text('Complete Care'), findsOneWidget);
    expect(find.text('1 done · 0 booked · 2 left'), findsOneWidget);
    expect(find.text('Book next visit'), findsOneWidget);
  });

  testWidgets('a plan visit costs ₹0 and has no coupon or credit', (t) async {
    final api = fixtureApi();
    final plan = await activePlan(api);
    await pumpAt(t, BookingFlowScreen(serviceId: 'wash-full', planId: plan.id),
        textScale: 1.0, saved: profile, overrides: fakeOverrides(api));
    await settle(t);
    await t.tap(find.text('Continue').last);
    await settle(t);
    await t.tap(find.text('Tmrw'));
    await settle(t);
    await t.tap(find.text('11:30 AM'));
    await settle(t);
    await t.tap(find.text('Continue').last);
    await settle(t);
    expect(find.text('Plan visit'), findsOneWidget);
    expect(find.text('₹0'), findsWidgets);
    expect(find.text('Add coupon'), findsNothing);
  });

  group('saved addresses on the server', () {
    Future<(ProviderContainer, FakeApi)> container([Map<String, Object> saved = const {}]) async {
      SharedPreferences.setMockInitialValues(saved);
      final prefs = await SharedPreferences.getInstance();
      final api = fixtureApi();
      final c = ProviderContainer(overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        ...fakeOverrides(api),
      ]);
      addTearDown(c.dispose);
      return (c, api);
    }

    test('saving copies to the server; deleting removes it there', () async {
      final (c, api) = await container();
      await c.read(addressBookProvider.notifier).save(const SavedAddress(
          id: 'home', label: AddressLabel.home,
          address: 'B-12, Pocket 3, Janakpuri, near metro · Parking: Basement parking'));
      final server = await api.addresses();
      expect(server.single.flat, 'B-12');
      expect(server.single.parking, 'Basement parking');
      expect(c.read(addressBookProvider).items.single.serverId, server.single.id);

      await c.read(addressBookProvider.notifier).remove('home');
      expect(await api.addresses(), isEmpty);
    });

    test('a new phone gets the saved addresses back', () async {
      final (c, api) = await container();
      await api.addAddress(const ApiAddress(
          label: 'work', flat: 'Plot 7', area: 'Okhla Phase 2', parking: 'Office parking'));
      await c.read(addressBookProvider.notifier).restoreFromServer();
      final book = c.read(addressBookProvider);
      expect(book.items.single.label, AddressLabel.work);
      expect(book.items.single.address, 'Plot 7, Okhla Phase 2 · Parking: Office parking');
      expect(c.read(profileProvider).address, book.items.single.address);
    });
  });

  test('prices on every screen follow the server catalog', () {
    final bucket = serviceById('monthly-bucket')!;
    expect(bucket.priceFor(CarType.hatchback), 799); // bundled
    useServerPrices({'monthly-bucket': {for (final c in CarType.values) c: 899}});
    expect(bucket.priceFor(CarType.hatchback), 899);
    expect(bucket.fromPrice, 899);
    useServerPrices({});
    expect(bucket.priceFor(CarType.hatchback), 799);
  });
}

/// Stands in for the phone's link opener: records the links, and says
/// whether an app opened them.
class _FakeLauncher extends UrlLauncherPlatform {
  final bool opens;
  final urls = <String>[];
  _FakeLauncher({required this.opens});

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => opens;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    return opens;
  }
}
