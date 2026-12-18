import 'package:cleancruisers_app/core/format.dart';
import 'package:cleancruisers_app/core/pricing.dart';
import 'package:cleancruisers_app/data/api/models.dart' show ApiCar, SlotPick;
import 'package:cleancruisers_app/screens/plans_screen.dart';
import 'package:cleancruisers_app/screens/delete_account_screen.dart';
import 'package:cleancruisers_app/screens/referral_screen.dart';
import 'package:cleancruisers_app/core/theme.dart';
import 'package:cleancruisers_app/data/api/fake/fake_api.dart';
import 'package:cleancruisers_app/data/auth_service.dart';
import 'package:cleancruisers_app/models/service.dart';
import 'package:cleancruisers_app/providers/api_providers.dart';
import 'package:cleancruisers_app/providers/app_providers.dart';
import 'package:cleancruisers_app/screens/addresses_screen.dart';
import 'package:cleancruisers_app/data/location/location_services.dart';
import 'package:cleancruisers_app/screens/auth/login_screen.dart';
import 'package:cleancruisers_app/screens/location/complete_details_screen.dart';
import 'package:cleancruisers_app/screens/location/map_pin_screen.dart';
import 'package:cleancruisers_app/screens/location/select_location_screen.dart';
import 'package:cleancruisers_app/screens/booking/booking_flow_screen.dart';
import 'package:cleancruisers_app/screens/booking_detail_screen.dart';
import 'package:cleancruisers_app/screens/booking_sent_screen.dart';
import 'package:cleancruisers_app/screens/bookings_screen.dart';
import 'package:cleancruisers_app/screens/home_screen.dart';
import 'package:cleancruisers_app/screens/profile_screen.dart';
import 'package:cleancruisers_app/screens/service_detail_screen.dart';
import 'package:cleancruisers_app/screens/services_screen.dart';
import 'package:cleancruisers_app/screens/splash_screen.dart';
import 'package:cleancruisers_app/screens/wallet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fixtures.dart';

/// Renders a screen at phone size and fails on any RenderFlex overflow.
Future<void> pumpAt(WidgetTester tester, Widget screen,
    {required double textScale,
    Map<String, Object> saved = const {},
    List<Override> overrides = const []}) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize =
      const Size(360, 3000); // small phone, tall to lay out everything
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPrefsProvider.overrideWithValue(prefs), ...overrides],
    child: MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
            size: const Size(360, 3000),
            textScaler: TextScaler.linear(textScale)),
        child: screen,
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  // name -> (screen, saved data it starts with)
  final screens = <String, (Widget, Map<String, Object>)>{
    'Home': (const HomeScreen(), const {}),
    'Services': (const ServicesScreen(), const {}),
    'Services (detailing)': (
      const ServicesScreen(initialCategory: ServiceCategory.detailing),
      profile
    ),
    'Service detail (monthly)':
        (const ServiceDetailScreen(serviceId: 'monthly-3'), const {}),
    'Service detail (full detailing)':
        (const ServiceDetailScreen(serviceId: 'full-package'), const {}),
    'Profile': (const ProfileScreen(), profile),
    'Offers': (const WalletScreen(), profile),
    'My addresses': (const AddressesScreen(), profile),
    'My addresses (empty)': (const AddressesScreen(), const {}),
    'Login': (const LoginScreen(), const {}),
    'OTP': (
      const OtpScreen(session: OtpSession(phone: '9876543210')),
      const {}
    ),
    'Sign up: name and car': (const NameScreen(), const {}),
    'Sign up: search': (const SelectLocationScreen(), const {}),
    'Sign up: details': (
      const CompleteDetailsScreen(
          spot: Spot(28.59, 77.03,
              area: 'Sector 13, Dwarka',
              pincode: '110075',
              name: 'Durga Pooja Apartments',
              full: 'Azad Hind Fauj Marg, Phase 1, Sector 13, Dwarka, Delhi 110075')),
      const {}
    ),
    'Sign up: map pin': (
      const MapPinScreen(
          start: Spot(28.62, 77.06,
              area: 'Janakpuri, New Delhi', pincode: '110058')),
      const {}
    ),
  };

  for (final scale in [1.0, 1.3]) {
    for (final e in screens.entries) {
      testWidgets('${e.key} has no overflow at text scale $scale',
          (tester) async {
        final (screen, prefs) = e.value;
        await pumpAt(tester, screen, textScale: scale, saved: prefs);
        expect(tester.takeException(), isNull);
      });
    }

    for (final e in {
      'Login (test build)': const LoginScreen(),
      'OTP (test build)': const OtpScreen(session: OtpSession(phone: '9876543210')),
    }.entries) {
      testWidgets('${e.key} has no overflow at text scale $scale', (tester) async {
        await pumpAt(tester, e.value, textScale: scale, overrides: [
          authServiceProvider.overrideWith(
              (ref) => FakeAuthService(FakeApi(), ref.watch(sharedPrefsProvider))),
        ]);
        expect(tester.takeException(), isNull);
      });
    }

    // Booking flow on the test-build server (contract §5).
    Future<void> step(WidgetTester t, String text) async {
      await t.tap(find.text(text).last);
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    final flows = <String, (Widget, Future<void> Function(WidgetTester)?)>{
      'Booking flow (plan)': (const BookingFlowScreen(serviceId: 'monthly-3'), null),
      'Booking flow (extras)': (const BookingFlowScreen(serviceId: 'wash-full'), null),
      'Booking flow: time': (
        const BookingFlowScreen(serviceId: 'wash-full'),
        (t) async {
          await step(t, 'Continue');
          await step(t, 'Tmrw');
          await step(t, '9:00 AM');
        }
      ),
      'Booking flow: review': (
        const BookingFlowScreen(serviceId: 'wash-full'),
        (t) async {
          await step(t, 'Continue');
          await step(t, 'Tmrw');
          await step(t, '9:00 AM');
          await step(t, 'Continue');
        }
      ),
      'Booking flow: plan review': (
        const BookingFlowScreen(serviceId: 'monthly-3'),
        (t) async {
          await step(t, 'Tmrw');
          await step(t, '9:00 AM');
          await step(t, 'Continue');
        }
      ),
    };
    for (final e in flows.entries) {
      testWidgets('${e.key} has no overflow at text scale $scale', (tester) async {
        final (screen, interact) = e.value;
        await pumpAt(tester, screen,
            textScale: scale, saved: profile, overrides: fakeOverrides(fixtureApi()));
        if (interact != null) await interact(tester);
        expect(tester.takeException(), isNull);
      });
    }

    // Bookings, detail and Home on the test-build server, in every state.
    for (final state in Fx.values) {
      testWidgets('Booking detail (${state.name}) has no overflow at text scale $scale',
          (tester) async {
        final api = fixtureApi();
        await pumpAt(
            tester,
            AfterBooking(
                api: api,
                state: state,
                then: (ref) => BookingDetailScreen(bookingRef: ref)),
            textScale: scale,
            saved: profile,
            overrides: fakeOverrides(api));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Booking not found'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
    for (final (name, state) in [
      ('Bookings (empty)', null),
      ('Bookings (upcoming)', Fx.confirmed),
      ('Bookings (past)', Fx.completed),
      ('Home (booked)', Fx.confirmed),
      ('Home (book again)', Fx.completed),
    ]) {
      testWidgets('$name has no overflow at text scale $scale', (tester) async {
        final api = fixtureApi();
        if (state != null) await fixtureBooking(api, state);
        final screen = name.startsWith('Home') ? const HomeScreen() : const BookingsScreen();
        await pumpAt(tester, screen,
            textScale: scale, saved: profile, overrides: fakeOverrides(api));
        await tester.pump(const Duration(milliseconds: 300));
        if (name == 'Bookings (past)') {
          await tester.tap(find.textContaining('Past'));
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(tester.takeException(), isNull);
      });
    }

    // Offers, referral and plans with real data on the test-build server.
    for (final (name, screen) in [
      ('Offers (with credit)', const WalletScreen()),
      ('Invite a friend', const ReferralScreen()),
      ('My plans', const PlansScreen()),
      ('Delete account', const DeleteAccountScreen()),
    ]) {
      testWidgets('$name has no overflow at text scale $scale', (tester) async {
        final api = fixtureApi();
        await fixtureBooking(api, Fx.completed);
        final a = (await api.addresses()).first;
        await api.buyPlan(
            clientRef: 'PL-L', planId: 'monthly-3',
            car: const ApiCar(CarType.hatchback, 'White Swift'), addressId: a.id!,
            firstVisit: SlotPick(addDays(dateOnly(DateTime.now()), 2), 9 * 60));
        await pumpAt(tester, screen,
            textScale: scale, saved: profile, overrides: fakeOverrides(api));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Booking sent has no overflow at text scale $scale', (tester) async {
      final api = fixtureApi();
      await pumpAt(
          tester,
          AfterRequest(api: api, then: (ref) => BookingSentScreen(bookingRef: ref)),
          textScale: scale,
          saved: profile,
          overrides: fakeOverrides(api));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Slot requested'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Splash renders at text scale $scale, then goes home',
        (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(initialLocation: '/splash', routes: [
        GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
        GoRoute(path: '/home', builder: (_, __) => const Text('HOME')),
      ]);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 1600));
      expect(tester.takeException(), isNull);
      expect(find.text('HOME'), findsNothing);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      expect(find.text('HOME'), findsOneWidget);
    });
  }
}
