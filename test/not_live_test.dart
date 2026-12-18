// Outside the area we serve: the customer learns it on Home and before
// picking a time (not when sending), can ask to be told when we launch, and
// every new address needs a pincode so the check happens at once.

import 'package:cleancruisers_app/core/theme.dart';
import 'package:cleancruisers_app/data/api/address_convert.dart';
import 'package:cleancruisers_app/data/api/fake/fake_api.dart';
import 'package:cleancruisers_app/models/booking.dart';
import 'package:cleancruisers_app/providers/app_providers.dart';
import 'package:cleancruisers_app/widgets/customer_sheets.dart' show AddressForm;
import 'package:cleancruisers_app/screens/booking/booking_flow_screen.dart';
import 'package:cleancruisers_app/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fixtures.dart';

Map<String, Object> profileAt(String address) => {
      'profile_v1': '{"name":"Rahul Sharma","phone":"9876543210",'
          '"address":"$address","car":"hatchback","carModel":"White Swift"}'
    };

const mumbai = 'Flat 4, Sea View, Colaba 400001';

Future<void> pump(WidgetTester tester, Widget screen, Map<String, Object> saved,
    {double textScale = 1.0}) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(360, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = fixtureApi();
  lastApi = api;
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPrefsProvider.overrideWithValue(prefs), ...fakeOverrides(api)],
    child: MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
            size: const Size(360, 2000), textScaler: TextScaler.linear(textScale)),
        child: screen,
      ),
    ),
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

late FakeApi lastApi;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Home says at once that we are not in the area, and takes "Notify me"',
      (tester) async {
    await pump(tester, const HomeScreen(), profileAt(mumbai));
    expect(find.text('We\'re not in your area yet'), findsOneWidget);
    expect(find.text('Popular services'), findsNothing);

    await tester.tap(find.text('Notify me when we launch'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('You\'re on the list'), findsOneWidget);
    final saved = lastApi.launchInterests['9876543210']!;
    expect(saved.pincode, '400001');
    expect(saved.area, 'Colaba');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home is the normal one in the served area', (tester) async {
    await pump(tester, const HomeScreen(), profileAt('B-12, Janakpuri 110058'));
    expect(find.text('We\'re not in your area yet'), findsNothing);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('Home (not in the area) has no overflow at text scale $scale',
        (tester) async {
      await pump(tester, const HomeScreen(), profileAt(mumbai), textScale: scale);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('booking stops before the time step outside the area', (tester) async {
    await pump(tester, const BookingFlowScreen(serviceId: 'wash-full'), profileAt(mumbai));
    expect(find.text('We\'re not in this area yet'), findsOneWidget);
    expect(find.text('Pick a time'), findsNothing);
    expect(find.text('Change address'), findsOneWidget);
  });

  testWidgets('an older address without pincode or pin is asked for one first',
      (tester) async {
    await pump(tester, const BookingFlowScreen(serviceId: 'wash-full'),
        profileAt('House 9, Some Colony'));
    expect(find.text('Add your pincode'), findsWidgets);
    expect(find.text('Pick a time'), findsNothing);
  });

  testWidgets('the address form checks the pincode as it is typed', (tester) async {
    await pump(
        tester,
        Scaffold(
            body: ListView(
                children: [AddressForm(onChanged: (_, __) {})])),
        const {});
    await tester.enterText(find.widgetWithText(TextField, 'Pincode'), '400001');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('We\'re not in this area yet'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Pincode'), '110058');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Great, we serve this spot.'), findsOneWidget);
  });

  group('pincode in the address line', () {
    test('compose, split and read back', () {
      final line = composeAddress(
          {'flat': 'B-12', 'area': 'Janakpuri', 'pincode': '110058', 'landmark': 'metro'});
      expect(line, 'B-12, Janakpuri 110058, near metro');
      expect(pincodeOf(line), '110058');
      expect(splitPincode('Janakpuri 110058'), ('Janakpuri', '110058'));
      expect(splitPincode('Janakpuri'), ('Janakpuri', ''));
      expect(isPincode('011005'), isFalse);
      expect(isPincode('110058'), isTrue);
    });

    test('goes to the server and comes back the same', () {
      final a = apiAddressFromLine('B-12, Janakpuri 110058, near metro', null)!;
      expect(a.pincode, '110058');
      expect(lineOfApiAddress(a), 'B-12, Janakpuri 110058, near metro');
    });
  });
}
