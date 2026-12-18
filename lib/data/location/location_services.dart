// Where the customer's car is: search for a place (Google Places), the
// phone's GPS, and the area and pincode of a map point (the phone's own
// geocoder, free). Screens talk to these through providers so tests and
// builds without a Maps key swap them out.

import 'dart:ui' show Locale;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';

import '../../core/constants.dart';

/// A point on the map with its area and pincode, as far as they are known.
class Spot {
  final double lat, lng;
  final String area; // "Sector 13, Dwarka"
  final String pincode; // "110075", or '' when the geocoder has none

  /// The place's own name when known ("Durga Pooja Apartments"): shown on
  /// the pin and filled in as the building.
  final String name;

  /// The whole address as Google or the phone writes it, for the card.
  final String full;
  const Spot(this.lat, this.lng,
      {this.area = '', this.pincode = '', this.name = '', this.full = ''});

  Spot copyWith({double? lat, double? lng, String? name}) => Spot(
      lat ?? this.lat, lng ?? this.lng,
      area: area, pincode: pincode, name: name ?? this.name, full: full);

  /// Metres to [o] (flat-earth, fine for a few hundred metres).
  double metresTo(Spot o) {
    const m = 111320.0;
    final dy = (lat - o.lat) * m;
    final dx = (lng - o.lng) * m * 0.88; // cos(28°)
    return sqrt(dx * dx + dy * dy);
  }

  /// "lat,lng" as the address book keeps it.
  String get pin => '${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}';
}

/// One search result.
class PlaceHit {
  final String id, title, subtitle;
  const PlaceHit(this.id, this.title, this.subtitle);
}

/// Searching places by name.
abstract class PlaceSearch {
  bool get available;
  Future<List<PlaceHit>> search(String query);
  Future<Spot?> spotOf(String placeId);
}

/// Area and pincode of a point, and the point of a pincode.
abstract class Geo {
  Future<Spot> describe(double lat, double lng);
  Future<Spot?> ofPincode(String pincode);
}

/// No Maps key (or a test): no search; the pincode still works.
class NoPlaceSearch implements PlaceSearch {
  const NoPlaceSearch();
  @override
  bool get available => false;
  @override
  Future<List<PlaceHit>> search(String query) async => const [];
  @override
  Future<Spot?> spotOf(String placeId) async => null;
}

/// Google Places (New) over HTTPS, kept to India and leaning to Delhi NCR.
/// The key is restricted to this Android app, so each call says which app
/// it is (package + signing SHA-1, from the app itself).
class GooglePlaceSearch implements PlaceSearch {
  GooglePlaceSearch(this._key, {http.Client? client})
      : _http = client ?? http.Client();
  final String _key;
  final http.Client _http;
  String _session = _newSession();
  Map<String, String>? _appHeaders;

  static const _base = 'https://places.googleapis.com/v1';
  static const _channel = MethodChannel('cleancruisers/app_id');

  static String _newSession() {
    final r = Random.secure();
    return List.generate(
        16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  Future<Map<String, String>> _headers() async {
    if (_appHeaders == null) {
      try {
        final m = await _channel.invokeMapMethod<String, String?>('signature');
        _appHeaders = {
          if (m?['package'] != null) 'X-Android-Package': m!['package']!,
          if (m?['sha1'] != null) 'X-Android-Cert': m!['sha1']!,
        };
      } catch (_) {
        _appHeaders = const {};
      }
    }
    return {
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': _key,
      ..._appHeaders!,
    };
  }

  @override
  bool get available => true;

  @override
  Future<List<PlaceHit>> search(String query) async {
    final r = await _http.post(Uri.parse('$_base/places:autocomplete'),
        headers: await _headers(),
        body: jsonEncode({
          'input': query,
          'includedRegionCodes': ['in'],
          'languageCode': 'en',
          'sessionToken': _session,
          'locationBias': {
            'rectangle': {
              'low': {'latitude': 28.35, 'longitude': 76.85},
              'high': {'latitude': 28.90, 'longitude': 77.45},
            }
          },
        }));
    if (r.statusCode != 200) throw Exception('places ${r.statusCode}');
    final list = (jsonDecode(r.body)['suggestions'] as List?) ?? const [];
    return [
      for (final s in list)
        if (s['placePrediction'] case final Map p)
          PlaceHit(
            p['placeId'] as String,
            p['structuredFormat']?['mainText']?['text'] as String? ??
                p['text']?['text'] as String? ??
                '',
            p['structuredFormat']?['secondaryText']?['text'] as String? ?? '',
          ),
    ];
  }

  @override
  Future<Spot?> spotOf(String placeId) async {
    final r = await _http.get(
        Uri.parse('$_base/places/$placeId?sessionToken=$_session'),
        headers: {
          ...await _headers(),
          'X-Goog-FieldMask':
              'location,addressComponents,displayName,formattedAddress',
        });
    _session = _newSession(); // a pick ends the search session (billing)
    if (r.statusCode != 200) return null;
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final loc = j['location'] as Map?;
    final lat = (loc?['latitude'] as num?)?.toDouble();
    final lng = (loc?['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    String part(String type) {
      for (final c in (j['addressComponents'] as List?) ?? const []) {
        if ((c['types'] as List?)?.contains(type) ?? false) {
          return c['longText'] as String? ?? '';
        }
      }
      return '';
    }

    return Spot(lat, lng,
        area: areaOf(part('sublocality_level_1'), part('locality')),
        pincode: part('postal_code'),
        name: (j['displayName']?['text'] as String? ?? '').trim(),
        full: (j['formattedAddress'] as String? ?? '')
            .replaceFirst(RegExp(r',\s*India$'), '')
            .trim());
  }
}

/// The phone's geocoder (Android / iOS), free and without a key.
class PhoneGeo implements Geo {
  PhoneGeo();
  late final _geo = geo.Geocoding(locale: const Locale('en', 'IN'));

  @override
  Future<Spot> describe(double lat, double lng) async {
    try {
      final marks = await _geo.placemarkFromCoordinates(lat, lng);
      final m = marks.firstOrNull;
      if (m == null) return Spot(lat, lng);
      String t(String? s) => (s ?? '').trim();
      final pincode = t(m.postalCode);
      final area = areaOf(
          [m.subLocality, m.thoroughfare]
                  .map(t)
                  .where((s) => s.isNotEmpty)
                  .firstOrNull ??
              '',
          t(m.locality));
      final parts = <String>[];
      for (final p in [m.name, m.thoroughfare, m.subLocality, m.locality, m.administrativeArea]) {
        final s = t(p);
        // Skip plus codes ("H2QF+9C") and repeats.
        if (s.isEmpty || s.contains('+') || parts.contains(s)) continue;
        parts.add(s);
      }
      final full = [
        parts.join(', '),
        if (pincode.isNotEmpty) pincode,
      ].where((s) => s.isNotEmpty).join(' ');
      return Spot(lat, lng, area: area, pincode: pincode, full: full);
    } catch (_) {
      return Spot(lat, lng);
    }
  }

  @override
  Future<Spot?> ofPincode(String pincode) async {
    try {
      final l = (await _geo.locationFromAddress('$pincode, India')).firstOrNull;
      return l == null ? null : Spot(l.latitude, l.longitude, pincode: pincode);
    } catch (_) {
      return null;
    }
  }
}

/// "Sector 13" + "New Delhi" → "Sector 13, New Delhi"; one part if the
/// other is missing or repeats it.
String areaOf(String local, String city) {
  final a = local.trim(), c = city.trim();
  if (a.isEmpty) return c;
  if (c.isEmpty || a.toLowerCase().contains(c.toLowerCase())) return a;
  return '$a, $c';
}

/// Why the phone's location isn't available, in words for the customer.
class LocationUnavailable implements Exception {
  final String message;
  const LocationUnavailable(this.message);
}

/// The phone's current position, asking for permission if needed.
Future<Spot> currentSpot() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const LocationUnavailable(
        'Your phone\'s location is off. Turn it on, or search instead.');
  }
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) {
    perm = await Geolocator.requestPermission();
  }
  if (perm == LocationPermission.denied ||
      perm == LocationPermission.deniedForever) {
    throw const LocationUnavailable(
        'Location permission is off. You can search or use your pincode.');
  }
  final p = await Geolocator.getCurrentPosition();
  return Spot(p.latitude, p.longitude);
}

final placeSearchProvider = Provider<PlaceSearch>((ref) =>
    kMapsKey.isEmpty ? const NoPlaceSearch() : GooglePlaceSearch(kMapsKey));

final geoProvider = Provider<Geo>((ref) => PhoneGeo());

/// The phone's position (tests replace it).
final currentSpotProvider =
    Provider<Future<Spot> Function()>((_) => currentSpot);

/// Draw a real Google map? Off without a key and in tests (a plain
/// stand-in is drawn instead; the pin still works).
final realMapProvider = Provider<bool>((_) => kMapsKey.isNotEmpty);
