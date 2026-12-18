import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/auth_service.dart' show OtpSession;
import '../data/location/location_services.dart' show Spot;
import '../screens/location/complete_details_screen.dart';
import '../screens/location/map_pin_screen.dart';
import '../screens/location/select_location_screen.dart';
import '../providers/api_providers.dart';
import '../models/service.dart';
import '../providers/app_providers.dart';
import '../screens/addresses_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/blog_detail_screen.dart';
import '../screens/blog_list_screen.dart';
import '../screens/booking/booking_flow_screen.dart';
import '../screens/booking_detail_screen.dart';
import '../screens/booking_sent_screen.dart';
import '../screens/bookings_screen.dart';
import '../screens/home_screen.dart';
import '../screens/main_shell.dart';
import '../screens/plans_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/delete_account_screen.dart';
import '../screens/referral_screen.dart';
import '../screens/service_detail_screen.dart';
import '../screens/services_screen.dart';
import '../screens/splash_screen.dart';
import '../screens/test_tools_screen.dart';
import '../screens/wallet_screen.dart';
import '../widgets/ui.dart';
import 'pricing.dart';

NoTransitionPage<void> _tab(Widget child) =>
    NoTransitionPage(child: _TabBack(child));

/// Back on a tab other than Home opens Home instead of closing the app.
///
/// It has to sit on the tab's own page, inside the shell's navigator: on
/// Android 14+ (predictive back) Flutter tells the system up front whether
/// the app wants the back gesture, and it asks the innermost navigator. A
/// PopScope around the whole shell is not seen there, so the system closed
/// the app from Services, My Bookings, Offers and Profile.
class _TabBack extends StatelessWidget {
  final Widget child;
  const _TabBack(this.child);

  @override
  Widget build(BuildContext context) {
    final home = GoRouterState.of(context).uri.path.startsWith('/home');
    return PopScope(
      canPop: home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/home');
      },
      child: child,
    );
  }
}

/// A screen outside the tabs. Opened with `push` it has a screen behind it
/// and back simply returns there. Opened with `go` (a button such as
/// "View booking", a redirect, a link) nothing is behind it, and Android
/// would close the app on back; it opens [parent] instead.
class _BackTo extends StatelessWidget {
  final String parent;
  final Widget child;
  const _BackTo(this.parent, this.child);

  @override
  Widget build(BuildContext context) {
    final first = ModalRoute.of(context)?.isFirst ?? false;
    return BackClosesKeyboard(
      canPop: !first,
      onBack: () => context.go(parent),
      child: child,
    );
  }
}

/// Re-runs the router's redirect whenever the signed-in user changes.
class _AuthRefresh extends ChangeNotifier {
  late final StreamSubscription<Object?> _sub;
  _AuthRefresh(Stream<Object?> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  /// Something else the redirect depends on changed (the saved profile).
  void ping() => notifyListeners();

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Customers log in with a phone OTP, then give their name, car and address
/// once (so bookings never ask for them). Builds where OTP login isn't
/// available (no Firebase, not a test build) skip the gate; the server then
/// refuses bookings, and the app says so.
String? authRedirect(
  String path, {
  required bool configured,
  required bool signedIn,
  required bool hasName,
  bool hasSetup = true,
}) {
  if (path == '/') return '/home';
  if (path == '/splash' || !configured) return null;
  final onLogin = path.startsWith('/login');
  const onboarding = {
    '/login/name',
    '/login/address',
    '/login/search',
    '/login/details',
  };
  if (!signedIn) {
    return onLogin && !onboarding.contains(path) ? null : '/login';
  }
  if (!hasName) return path == '/login/name' ? null : '/login/name';
  // Back from the address step re-opens the name step.
  if (!hasSetup) return onboarding.contains(path) ? null : '/login/address';
  return onLogin ? '/home' : null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authServiceProvider);
  final refresh = _AuthRefresh(auth.changes);
  ref.onDispose(refresh.dispose);
  ref.listen(profileProvider.select((p) => p.address.trim().isNotEmpty),
      (_, __) => refresh.ping());
  ref.listen(setupSkippedProvider, (_, __) => refresh.ping());
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      state.uri.path,
      configured: auth.available,
      signedIn: auth.signedIn,
      hasName: auth.name != null,
      // An address is enough: the car size is asked when booking.
      hasSetup: ref.read(profileProvider).address.trim().isNotEmpty ||
          ref.read(setupSkippedProvider),
    ),
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: Center(
        child: EmptyState(
          icon: Icons.explore_off_outlined,
          title: 'Page not found',
          message: 'This link doesn\'t lead anywhere.',
          action: PrimaryButton(
              label: 'Go to home',
              expand: false,
              onPressed: () => context.go('/home')),
        ),
      ),
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(
        path: '/login/otp',
        redirect: (_, s) => s.extra is OtpSession ? null : '/login',
        builder: (_, s) => OtpScreen(session: s.extra! as OtpSession),
      ),
      GoRoute(path: '/login/name', builder: (_, __) => const NameScreen()),
      // Sign-up location: the map first, search on top, then the details.
      GoRoute(
          path: '/login/address',
          builder: (_, s) => MapPinScreen(start: s.extra as Spot?)),
      GoRoute(
          path: '/login/search',
          builder: (_, __) => const SelectLocationScreen()),
      GoRoute(
        path: '/login/details',
        redirect: (_, s) => s.extra is Spot ? null : '/login/address',
        builder: (_, s) => CompleteDetailsScreen(spot: s.extra! as Spot),
      ),
      // Another address after sign-up: the same screens, then back.
      GoRoute(
          path: '/address/new',
          builder: (_, s) =>
              MapPinScreen(adding: true, locate: s.extra == true)),
      GoRoute(
          path: '/address/new/search',
          builder: (_, __) => const SelectLocationScreen()),
      GoRoute(
        path: '/address/new/details',
        redirect: (_, s) => s.extra is Spot ? null : '/address/new',
        builder: (_, s) =>
            CompleteDetailsScreen(spot: s.extra! as Spot, adding: true),
      ),
      if (kFakeServer)
        GoRoute(
            path: '/test-tools',
            builder: (_, __) => const _BackTo('/profile', TestToolsScreen())),
      ShellRoute(
        builder: (_, __, child) => MainShell(child: child),
        routes: [
          GoRoute(
              path: '/home', pageBuilder: (_, __) => _tab(const HomeScreen())),
          GoRoute(
            path: '/services',
            pageBuilder: (_, s) {
              final cat = s.uri.queryParameters['cat'];
              return _tab(ServicesScreen(
                key: ValueKey(cat),
                initialCategory: ServiceCategory.values
                    .where((c) => c.name == cat)
                    .firstOrNull,
              ));
            },
          ),
          GoRoute(
              path: '/bookings',
              pageBuilder: (_, __) => _tab(const BookingsScreen())),
          // CleanCredit: credit balance + offers (coupons).
          GoRoute(
              path: '/wallet',
              pageBuilder: (_, __) => _tab(const WalletScreen())),
          GoRoute(
              path: '/profile',
              pageBuilder: (_, __) => _tab(const ProfileScreen())),
        ],
      ),
      GoRoute(
        path: '/service/:id',
        builder: (_, s) => _BackTo('/services',
            ServiceDetailScreen(serviceId: s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/book/:id',
        builder: (_, s) {
          final car = s.uri.queryParameters['car'];
          return BookingFlowScreen(
            serviceId: s.pathParameters['id']!,
            initialCar: CarType.values.where((c) => c.name == car).firstOrNull,
            planId: s.uri.queryParameters['plan'],
          );
        },
      ),
      GoRoute(
        path: '/booking-sent/:ref',
        builder: (_, s) =>
            BookingSentScreen(bookingRef: s.pathParameters['ref']!),
      ),
      GoRoute(
        path: '/bookings/:ref',
        builder: (_, s) => _BackTo('/bookings',
            BookingDetailScreen(bookingRef: s.pathParameters['ref']!)),
      ),
      GoRoute(
          path: '/addresses',
          builder: (_, __) => const _BackTo('/profile', AddressesScreen())),
      GoRoute(
          path: '/plans',
          builder: (_, __) => const _BackTo('/profile', PlansScreen())),
      GoRoute(
          path: '/delete-account',
          builder: (_, __) => const _BackTo('/profile', DeleteAccountScreen())),
      GoRoute(
          path: '/referral',
          builder: (_, __) => const _BackTo('/profile', ReferralScreen())),
      GoRoute(
          path: '/blog',
          builder: (_, __) => const _BackTo('/profile', BlogListScreen())),
      GoRoute(
        path: '/blog/:id',
        builder: (_, s) =>
            _BackTo('/blog', BlogDetailScreen(id: s.pathParameters['id']!)),
      ),
    ],
  );
});
