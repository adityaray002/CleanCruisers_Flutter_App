// Riverpod access to the server (docs/API_CONTRACT.md) and to customer login.
//
// Build flags:
//   --dart-define=FAKE_SERVER=true        in-app fake ShineStaff + test login
//                                         (OTP 123456); data kept on the phone
//   --dart-define=API_BASE_URL=https://…  the real ShineStaff, Firebase OTP login
//   + --dart-define=DEV_LOGIN=true        …with a test login instead of Firebase
//                                         (any number, OTP 123456; the server
//                                         must allow it: APP_AUTH_DEV=true and
//                                         APP_ENV=staging)

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api/api.dart';
import '../data/api/fake/fake_api.dart';
import '../data/api/http_api.dart';
import '../data/api/models.dart';
import '../data/auth_service.dart';
import 'app_providers.dart';

const kFakeServer = bool.fromEnvironment('FAKE_SERVER');
const kApiBaseUrl = String.fromEnvironment('API_BASE_URL');
const kDevLogin = bool.fromEnvironment('DEV_LOGIN');

const _fakeStateKey = 'fake_server_v1';

/// The single fake server of a test build. Its state is saved on the phone
/// after every change, so bookings survive an app restart.
final fakeApiProvider = Provider<FakeApi>((ref) {
  final prefs = ref.watch(sharedPrefsProvider);
  final api = FakeApi();
  final saved = prefs.getString(_fakeStateKey);
  if (saved != null) {
    try {
      api.restore(Map<String, dynamic>.from(jsonDecode(saved) as Map));
    } on Object {
      // A state from an older build: start fresh rather than crash.
    }
  }
  api.onChange = () => prefs.setString(_fakeStateKey, jsonEncode(api.toJson()));
  return api;
});

final Provider<CleanCruisersApi> apiProvider = Provider<CleanCruisersApi>((ref) {
  if (kFakeServer) return ref.watch(fakeApiProvider);
  return HttpApi(kApiBaseUrl,
      token: ({bool refresh = false}) => ref.read(authServiceProvider).idToken(refresh: refresh));
});

/// Customer login: the fake OTP in test builds, Firebase otherwise.
final Provider<AuthService> authServiceProvider = Provider<AuthService>((ref) {
  if (kFakeServer) {
    return FakeAuthService(ref.watch(fakeApiProvider), ref.watch(sharedPrefsProvider));
  }
  if (kDevLogin) {
    return DevAuthService(ref.watch(sharedPrefsProvider),
        pushName: (name) => ref.read(apiProvider).updateMe(name: name));
  }
  return FirebaseAuthService();
});

final apiConfigProvider = FutureProvider<ApiConfig>((ref) => ref.watch(apiProvider).config());

/// The server's services and prices. Loaded once at start, so a single
/// failed try (a server still waking up, a weak signal) used to stick until
/// the customer tapped "Try again"; it now retries a few times first.
final catalogProvider = FutureProvider<Catalog>((ref) {
  final api = ref.watch(apiProvider);
  // A build made without a server address fails the same way every time.
  if (api is HttpApi && api.baseUrl.isEmpty) return api.catalog();
  return retryWhileUnavailable(api.catalog);
});

/// Runs [call] again after each delay while the server can't be reached.
/// Other errors (bad request, not allowed) are not retried.
Future<T> retryWhileUnavailable<T>(Future<T> Function() call,
    {List<Duration> delays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
    ]}) async {
  for (final d in delays) {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.code != ApiCode.unavailable) rethrow;
    }
    await Future<void>.delayed(d);
  }
  return call();
}

final publicOffersProvider =
    FutureProvider<List<PublicOffer>>((ref) => ref.watch(apiProvider).offers());

/// Do we serve this spot? (contract `GET /coverage`), keyed by
/// [coverageKey]. Uses the map pin, or a pincode in the address line.
final coverageProvider =
    FutureProvider.autoDispose.family<Coverage, String>((ref, key) async {
  final i = key.indexOf('|');
  final line = key.substring(0, i), pin = key.substring(i + 1);
  final ll = pin.split(',');
  final lat = ll.length == 2 ? double.tryParse(ll[0]) : null;
  final lng = ll.length == 2 ? double.tryParse(ll[1]) : null;
  final pincode = RegExp(r'\b\d{6}\b').firstMatch(line)?.group(0);
  if (lat == null && pincode == null) return Coverage.unverified;
  final r = await ref
      .watch(apiProvider)
      .coverage(lat: lat, lng: lng, pincode: pincode);
  return r.coverage;
});

String coverageKey(String line, String? pin) => '$line|${pin ?? ''}';

/// The signed-in customer. Loads again on every login, logout or switch of
/// number (so one account's credit or codes never show for the next);
/// invalidate after profile edits.
final meProvider = FutureProvider<Me>((ref) {
  // Only when the number changes: Firebase also sends an event as soon as
  // it's listened to, which must not reload (or it would never stop).
  final auth = ref.watch(authServiceProvider);
  final phoneAtLoad = auth.phone;
  final sub = auth.changes.listen((_) {
    if (auth.phone != phoneAtLoad) ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);
  return ref.watch(apiProvider).me();
});
