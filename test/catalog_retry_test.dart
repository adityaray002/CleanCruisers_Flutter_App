// The price list is loaded once at app start. A failed try (a server still
// waking up, a weak signal) must not leave booking stuck on "Couldn't load
// prices".

import 'package:cleancruisers_app/core/theme.dart';
import 'package:cleancruisers_app/data/api/fake/fake_api.dart';
import 'package:cleancruisers_app/data/api/models.dart';
import 'package:cleancruisers_app/providers/api_providers.dart';
import 'package:cleancruisers_app/providers/app_providers.dart';
import 'package:cleancruisers_app/screens/booking/booking_flow_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fixtures.dart';

/// The test server, but the catalog fails while [down] is true.
class _Flaky extends FakeApi {
  bool down = true;
  int tries = 0;
  int? upAfter; // comes back by itself after this many tries

  @override
  Future<Catalog> catalog() {
    tries++;
    if (upAfter != null && tries > upAfter!) down = false;
    if (down) {
      throw const ApiException(
          ApiCode.unavailable, "Couldn't reach CleanCruisers.");
    }
    return super.catalog();
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('the catalog is tried again while the server is waking up', () async {
    final api = _Flaky()..upAfter = 2;
    final catalog = await retryWhileUnavailable(api.catalog,
        delays: const [Duration.zero, Duration.zero, Duration.zero]);
    expect(catalog.services, isNotEmpty);
    expect(api.tries, 3);
  });

  test('other errors are not retried', () async {
    var tries = 0;
    await expectLater(
        retryWhileUnavailable<void>(() async {
          tries++;
          throw const ApiException(ApiCode.invalidInput, 'no');
        }, delays: const [Duration.zero]),
        throwsA(isA<ApiException>()));
    expect(tries, 1);
  });

  testWidgets(
      'opening a booking after the catalog failed at start loads the prices',
      (t) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = _Flaky();
    final c = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      ...fakeOverrides(api),
    ]);
    addTearDown(c.dispose);

    // App start: the server is unreachable through every retry.
    c.listen(catalogProvider, (_, __) {});
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(c.read(catalogProvider).hasError, isTrue);

    // The server is back; the customer skips setup and opens Full wash.
    api.down = false;
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
          theme: AppTheme.light,
          home: const BookingFlowScreen(serviceId: 'wash-full')),
    ));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text("Couldn't load prices"), findsNothing);
    expect(c.read(catalogProvider).hasValue, isTrue);
  });
}
