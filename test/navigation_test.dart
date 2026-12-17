import 'package:cleancruisers_app/core/router.dart';
import 'package:cleancruisers_app/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late GoRouter router;
  late bool appClosed;
  // What the app last told Android 14+ (predictive back): true = "the app
  // handles back here", false = "the system may close the app".
  bool? frameworkHandlesBack;

  // Home has looping animations, so pumpAndSettle would never return.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appClosed = false;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') appClosed = true;
      return null;
    });
    final container = ProviderContainer(
        overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    router = container.read(routerProvider);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        // What the app would tell Android (SystemNavigator.setFrameworkHandlesBack).
        onNavigationNotification: (n) {
          frameworkHandlesBack = n.canHandlePop;
          return true;
        },
      ),
    ));
    router.go('/home');
    await settle(tester);
  }

  // The screen on top. (After `push` the URL stays the one below, so read
  // the top of the stack instead.)
  String location() =>
      router.routerDelegate.currentConfiguration.matches.last.matchedLocation;

  Future<void> pressBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  testWidgets('back on a tab returns to Home instead of closing the app',
      (tester) async {
    await pumpApp(tester);
    for (final tab in ['/services', '/bookings', '/profile']) {
      router.go(tab);
      await settle(tester);
      await pressBack(tester);
      expect(location(), '/home', reason: 'back from $tab');
      expect(appClosed, isFalse, reason: 'back from $tab');
    }
  });

  testWidgets(
      'on Android 14+ the app claims back on every tab except Home, '
      'so the system does not close it', (tester) async {
    await pumpApp(tester);
    expect(frameworkHandlesBack ?? false, isFalse, reason: 'Home');
    for (final tab in [
      '/services?cat=detailing',
      '/bookings',
      '/wallet',
      '/profile'
    ]) {
      router.go(tab);
      await settle(tester);
      expect(frameworkHandlesBack, isTrue, reason: tab);
      router.go('/home');
      await settle(tester);
      expect(frameworkHandlesBack, isFalse, reason: 'Home after $tab');
    }
    // Tab to tab, without Home in between.
    router.go('/services');
    await settle(tester);
    router.go('/profile');
    await settle(tester);
    expect(frameworkHandlesBack, isTrue, reason: 'services then profile');
    // Screens outside the tabs, opened with nothing behind them.
    for (final screen in ['/plans', '/referral', '/blog', '/addresses']) {
      router.go(screen);
      await settle(tester);
      expect(frameworkHandlesBack, isTrue, reason: screen);
    }
  });

  testWidgets('back on Home closes the app', (tester) async {
    await pumpApp(tester);
    await pressBack(tester);
    expect(appClosed, isTrue);
  });

  testWidgets('back on a pushed screen returns to the tab it came from',
      (tester) async {
    await pumpApp(tester);
    router.go('/services');
    await settle(tester);
    router.push('/service/wash-full');
    await settle(tester);
    await pressBack(tester);
    expect(location(), '/services');
    expect(appClosed, isFalse);
  });

  testWidgets(
      'back on a screen opened without one behind it goes to its parent, '
      'never closes the app', (tester) async {
    await pumpApp(tester);
    // e.g. "View booking" after sending one opens the booking with `go`.
    const parents = {
      '/bookings/CC-1234': '/bookings',
      '/service/wash-full': '/services',
      '/addresses': '/profile',
      '/plans': '/profile',
      '/referral': '/profile',
      '/blog': '/profile',
      '/blog/e20-petrol-car-maintenance-tips': '/blog',
    };
    for (final MapEntry(key: screen, value: parent) in parents.entries) {
      router.go(screen);
      await settle(tester);
      await pressBack(tester);
      expect(location(), parent, reason: 'back from $screen');
      expect(appClosed, isFalse, reason: 'back from $screen');
    }
  });

  testWidgets('back on a pushed screen still returns to where it came from',
      (tester) async {
    await pumpApp(tester);
    router.go('/profile');
    await settle(tester);
    router.push('/blog');
    await settle(tester);
    router.push('/blog/e20-petrol-car-maintenance-tips');
    await settle(tester);
    await pressBack(tester);
    expect(location(), '/blog');
    await pressBack(tester);
    expect(location(), '/profile');
    await pressBack(tester);
    expect(location(), '/home');
    expect(appClosed, isFalse);
  });
}
