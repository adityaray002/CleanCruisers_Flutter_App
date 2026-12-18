// Sign-up location, Snabbit-style: search or GPS, a pin on the map with the
// area check, confirm → Home. The flat and parking are asked once, before
// the first booking.

import 'package:cleancruisers_app/core/theme.dart';
import 'package:cleancruisers_app/data/api/address_convert.dart';
import 'package:cleancruisers_app/data/location/location_services.dart';
import 'package:cleancruisers_app/models/address.dart';
import 'package:cleancruisers_app/providers/app_providers.dart';
import 'package:cleancruisers_app/screens/booking/booking_flow_screen.dart';
import 'package:cleancruisers_app/screens/location/complete_details_screen.dart';
import 'package:cleancruisers_app/screens/location/map_pin_screen.dart';
import 'package:cleancruisers_app/screens/location/select_location_screen.dart';
import 'package:cleancruisers_app/widgets/customer_sheets.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fixtures.dart';

class FakeSearch implements PlaceSearch {
  @override
  bool get available => true;
  @override
  Future<List<PlaceHit>> search(String query) async => const [
        PlaceHit(
            'p1', 'Durga Pooja Apartments', 'Sector 13, Dwarka, New Delhi'),
      ];
  @override
  Future<Spot?> spotOf(String placeId) async =>
      const Spot(28.59, 77.03,
          area: 'Sector 13, Dwarka',
          pincode: '110075',
          name: 'Durga Pooja Apartments',
          full: 'Sector 13, Dwarka, Delhi 110075');
}

class FakeGeo implements Geo {
  @override
  Future<Spot> describe(double lat, double lng) async =>
      Spot(lat, lng, area: 'Janakpuri, New Delhi', pincode: '110058');
  @override
  Future<Spot?> ofPincode(String pincode) async =>
      Spot(28.62, 77.06, pincode: pincode);
}

late ProviderContainer container;

Future<void> pump(WidgetTester tester, Widget screen,
    {Map<String, Object> saved = const {},
    List<Override> extra = const []}) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(360, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = fixtureApi();
  container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    ...fakeOverrides(api),
    geoProvider.overrideWithValue(FakeGeo()),
    ...extra,
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(theme: AppTheme.light, home: screen),
  ));
  await settle(tester);
}

/// The sign-up location screens with their routes (Home is a stand-in).
Future<void> pumpFlow(WidgetTester tester,
    {Spot? start, List<Override> extra = const []}) async {
  final router = GoRouter(initialLocation: '/login/address', routes: [
    GoRoute(
        path: '/login/address',
        builder: (_, __) => MapPinScreen(start: start)),
    GoRoute(
        path: '/login/search',
        builder: (_, __) => const SelectLocationScreen()),
    GoRoute(
        path: '/login/details',
        builder: (_, s) => CompleteDetailsScreen(spot: s.extra! as Spot)),
    GoRoute(path: '/login/name', builder: (_, __) => const Text('Name step')),
  ]);
  SharedPreferences.setMockInitialValues(const {});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(360, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    ...fakeOverrides(fixtureApi()),
    geoProvider.overrideWithValue(FakeGeo()),
    currentSpotProvider.overrideWithValue(
        () async => throw const LocationUnavailable('off')),
    ...extra,
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  ));
  await settle(tester);
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const detailsNeeded = {
  'profile_v1': '{"name":"Rahul Sharma","phone":"9876543210",'
      '"address":"Janakpuri, New Delhi 110058","pin":"28.62,77.06",'
      '"car":"hatchback","carModel":"White Swift"}',
  'addresses_v1': '{"items":[{"id":"home","label":"home",'
      '"address":"Janakpuri, New Delhi 110058","pin":"28.62,77.06",'
      '"needsDetails":true}],"selectedId":"home"}',
};

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets(
      'map → confirm → complete details saves Home with the flat and parking',
      (tester) async {
    await pumpFlow(tester,
        start: const Spot(28.59, 77.03,
            area: 'Sector 13, Dwarka',
            pincode: '110075',
            name: 'Durga Pooja Apartments',
            full: 'Azad Hind Fauj Marg, Sector 13, Dwarka, Delhi 110075'));
    // The pin and the card name the place; the area check answers.
    expect(find.text('Durga Pooja Apartments'), findsNWidgets(2));
    expect(find.textContaining('Azad Hind Fauj Marg'), findsOneWidget);
    expect(find.textContaining('We wash cars here', findRichText: true),
        findsOneWidget);
    expect(find.widgetWithText(TextField, 'Pincode'), findsNothing);

    await tester.tap(find.text('Confirm location'));
    await settle(tester);
    expect(find.text('Complete details'), findsOneWidget);
    // The building comes from the search; the flat is needed.
    expect(find.widgetWithText(TextField, 'Durga Pooja Apartments'),
        findsOneWidget);
    await tester.tap(find.text('Confirm details'));
    await settle(tester);
    expect(container.read(addressBookProvider).selected, isNull);

    await tester.enterText(
        find.widgetWithText(TextField, 'Flat no. / Floor no.'), 'B-104');
    await tester.tap(find.text('Open'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Pillar / bay no. (optional)'), 'Gate 2');
    await tester.pump();
    await tester.tap(find.text('Confirm details'));
    await settle(tester);
    final home = container.read(addressBookProvider).selected!;
    expect(home.label, AddressLabel.home);
    expect(home.address,
        'B-104, Durga Pooja Apartments, Sector 13, Dwarka 110075 · Parking: Open Driveway · Gate 2');
    expect(home.needsDetails, isFalse);
    expect(home.pin, '28.59000,77.03000');
    expect(container.read(profileProvider).address, home.address);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Add a new address later: the same map and details, then back, '
      'keeping Home', (tester) async {
    final router = GoRouter(initialLocation: '/book', routes: [
      GoRoute(
        path: '/book',
        builder: (_, __) => Consumer(
          builder: (context, ref, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showAddressSheet(context, ref),
                child: const Text('Booking: change address'),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
          path: '/address/new',
          builder: (_, s) =>
              MapPinScreen(adding: true, locate: s.extra == true)),
      GoRoute(
          path: '/address/new/search',
          builder: (_, __) => const SelectLocationScreen()),
      GoRoute(
          path: '/address/new/details',
          builder: (_, s) =>
              CompleteDetailsScreen(spot: s.extra! as Spot, adding: true)),
    ]);
    SharedPreferences.setMockInitialValues(const {});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(360, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      ...fakeOverrides(fixtureApi()),
      geoProvider.overrideWithValue(FakeGeo()),
      placeSearchProvider.overrideWithValue(FakeSearch()),
      currentSpotProvider
          .overrideWithValue(() async => const Spot(28.62, 77.06)),
    ]);
    addTearDown(container.dispose);
    const home = SavedAddress(
        id: 'home',
        label: AddressLabel.home,
        address: 'A-1, Janakpuri, New Delhi 110058',
        pin: '28.62000,77.06000');
    await container.read(addressBookProvider.notifier).save(home);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await settle(tester);

    await tester.tap(find.text('Booking: change address'));
    await settle(tester);
    await tester.tap(find.text('Add a new address'));
    await settle(tester);
    // The map, without the sign-up "skip"; search brings a place back.
    expect(find.text('Confirm location'), findsOneWidget);
    expect(find.text('Skip, just browsing'), findsNothing);
    await tester.tap(find.text('Search society, area or pincode'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Durga Pooja');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    await tester.tap(find.text('Durga Pooja Apartments'));
    await settle(tester);
    await tester.tap(find.text('Confirm location'));
    await settle(tester);

    // Home is taken: the new one is named Work unless changed.
    expect(find.text('Complete details'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Flat no. / Floor no.'), 'C-9');
    await tester.pump();
    await tester.tap(find.text('Confirm details'));
    await settle(tester);

    expect(find.text('Booking: change address'), findsOneWidget);
    final book = container.read(addressBookProvider);
    expect(book.items, hasLength(2));
    expect(book.items.first.address, home.address);
    expect(book.selected!.label, AddressLabel.work);
    expect(book.selected!.address, startsWith('C-9, Durga Pooja Apartments'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add from the map: back returns where it came from',
      (tester) async {
    final router = GoRouter(initialLocation: '/addresses', routes: [
      GoRoute(
        path: '/addresses',
        builder: (context, __) => Scaffold(
          body: TextButton(
            onPressed: () => context.push('/address/new'),
            child: const Text('Addresses page'),
          ),
        ),
      ),
      GoRoute(
          path: '/address/new',
          builder: (_, __) => const MapPinScreen(adding: true)),
    ]);
    SharedPreferences.setMockInitialValues(const {});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      ...fakeOverrides(fixtureApi()),
      geoProvider.overrideWithValue(FakeGeo()),
      currentSpotProvider.overrideWithValue(
          () async => throw const LocationUnavailable('off')),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await settle(tester);
    await tester.tap(find.text('Addresses page'));
    await settle(tester);
    expect(find.text('Confirm location'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await settle(tester);
    expect(find.text('Addresses page'), findsOneWidget);
  });

  testWidgets('the map starts at the phone\'s location', (tester) async {
    await pumpFlow(tester, extra: [
      currentSpotProvider.overrideWithValue(() async => const Spot(28.62, 77.06)),
    ]);
    expect(find.text('Janakpuri, New Delhi'), findsOneWidget);
    expect(find.textContaining('We wash cars here', findRichText: true),
        findsOneWidget);
  });

  testWidgets('outside the area the map says so', (tester) async {
    await pumpFlow(tester,
        start: const Spot(18.92, 72.83, area: 'Colaba, Mumbai', pincode: '400001'));
    expect(find.textContaining('Not in your area yet', findRichText: true),
        findsOneWidget);
  });

  testWidgets('no pincode from the map: it is asked before confirming',
      (tester) async {
    await pumpFlow(tester,
        start: const Spot(28.62, 77.06),
        extra: [geoProvider.overrideWithValue(_NoPincodeGeo())]);
    expect(find.widgetWithText(TextField, 'Pincode'), findsOneWidget);
    await tester.tap(find.text('Confirm location'));
    await settle(tester);
    expect(find.text('Complete details'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Pincode'), '110058');
    await settle(tester);
    expect(find.textContaining('We wash cars here', findRichText: true),
        findsOneWidget);
  });

  testWidgets('search from the map comes back with the place', (tester) async {
    await pumpFlow(tester,
        start: const Spot(28.62, 77.06),
        extra: [placeSearchProvider.overrideWithValue(FakeSearch())]);
    await tester.tap(find.text('Search society, area or pincode'));
    await settle(tester);
    expect(find.text('Select location'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Durga Pooja');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    await tester.tap(find.text('Durga Pooja Apartments'));
    await settle(tester);
    expect(find.text('Select location'), findsNothing);
    expect(find.textContaining('Sector 13, Dwarka'), findsWidgets);
    expect(find.textContaining('110075'), findsWidgets);
  });

  testWidgets('search shows places; a pincode offers itself', (tester) async {
    await pump(tester, const SelectLocationScreen(),
        extra: [placeSearchProvider.overrideWithValue(FakeSearch())]);
    expect(find.text('Current location'), findsOneWidget);
    expect(find.text('Locate on map'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Durga Pooja');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(find.text('Durga Pooja Apartments'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '110058');
    await settle(tester);
    expect(find.text('Use pincode 110058'), findsOneWidget);
  });

  testWidgets('location off: says so plainly', (tester) async {
    await pump(tester, const SelectLocationScreen(), extra: [
      currentSpotProvider.overrideWithValue(() async =>
          throw const LocationUnavailable(
              'Location permission is off. You can search or use your pincode.')),
    ]);
    await tester.tap(find.text('Current location'));
    await settle(tester);
    expect(find.textContaining('Location permission is off'), findsOneWidget);
  });

  testWidgets('first booking asks the flat and parking once, then goes on',
      (tester) async {
    await pump(tester, const BookingFlowScreen(serviceId: 'wash-full'),
        saved: detailsNeeded);
    expect(find.text('Help our expert find your car'), findsOneWidget);
    expect(find.text('Pick a time'), findsNothing);
    // The area and pincode from the map are filled in already.
    expect(find.text('Janakpuri, New Delhi 110058'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Pincode'), findsNothing);

    await tester.enterText(
        find.widgetWithText(TextField, 'House / flat no.'), 'B-12');
    await settle(tester);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    final home = container.read(addressBookProvider).selected!;
    expect(home.needsDetails, isFalse);
    expect(home.address, startsWith('B-12, Janakpuri, New Delhi 110058'));
    expect(find.text('Help our expert find your car'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('parking details step has no overflow at $scale',
        (tester) async {
      await pump(
          tester,
          MediaQuery(
            data: MediaQueryData(
                size: const Size(360, 1600),
                textScaler: TextScaler.linear(scale)),
            child: const BookingFlowScreen(serviceId: 'wash-full'),
          ),
          saved: detailsNeeded);
      expect(tester.takeException(), isNull);
    });
  }

  test('a map-picked address goes to the server without a flat', () {
    final a = apiAddressFromLine('Janakpuri, New Delhi 110058', '28.62,77.06',
        areaOnly: true)!;
    expect(a.flat, '');
    expect(a.area, 'Janakpuri, New Delhi');
    expect(a.pincode, '110058');
    expect(a.pin?.lat, 28.62);
    expect(lineOfApiAddress(a), 'Janakpuri, New Delhi 110058');
  });

  test('Google Places answers become search results and a map spot', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final seen = <http.Request>[];
    final places = GooglePlaceSearch('test-key',
        client: MockClient((r) async {
      seen.add(r);
      if (r.url.path.endsWith('places:autocomplete')) {
        return http.Response(
            jsonEncode({
              'suggestions': [
                {
                  'placePrediction': {
                    'placeId': 'abc',
                    'structuredFormat': {
                      'mainText': {'text': 'Durga Pooja Apartments'},
                      'secondaryText': {'text': 'Sector 13, Dwarka'},
                    }
                  }
                },
                {'queryPrediction': {}},
              ]
            }),
            200);
      }
      return http.Response(
          jsonEncode({
            'location': {'latitude': 28.59, 'longitude': 77.03},
            'addressComponents': [
              {'longText': 'Sector 13', 'types': ['sublocality_level_1', 'sublocality']},
              {'longText': 'New Delhi', 'types': ['locality']},
              {'longText': '110075', 'types': ['postal_code']},
            ]
          }),
          200);
    }));
    final hits = await places.search('Durga');
    expect(hits.single.title, 'Durga Pooja Apartments');
    expect(hits.single.subtitle, 'Sector 13, Dwarka');
    final spot = (await places.spotOf('abc'))!;
    expect(spot.area, 'Sector 13, New Delhi');
    expect(spot.pincode, '110075');
    expect(spot.lat, 28.59);
    expect(seen.first.headers['X-Goog-Api-Key'], 'test-key');
    expect(jsonDecode(seen.first.body)['includedRegionCodes'], ['in']);
    expect(seen.last.headers['X-Goog-FieldMask'],
        'location,addressComponents,displayName,formattedAddress');
  });

  test('areaOf joins the locality and city once', () {
    expect(areaOf('Sector 13', 'New Delhi'), 'Sector 13, New Delhi');
    expect(areaOf('', 'Noida'), 'Noida');
    expect(areaOf('Gurgaon', 'Gurgaon'), 'Gurgaon');
  });
}

class _NoPincodeGeo implements Geo {
  @override
  Future<Spot> describe(double lat, double lng) async =>
      Spot(lat, lng, area: 'Somewhere');
  @override
  Future<Spot?> ofPincode(String pincode) async => null;
}
