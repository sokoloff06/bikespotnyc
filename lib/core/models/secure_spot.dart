import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';

/// Security tier for NYC secure & covered bicycle parking locations.
enum SecurityTier {
  /// Locked modular pods or transit lockers (Oonee, Tranzito, MTA).
  enclosedPod(
    wireValue: 'enclosed_pod',
    label: 'Enclosed Pod',
    shortLabel: 'Pods',
    semanticsLabel: 'Enclosed locked bike pods',
  ),

  /// Commercial indoor parking garages mandated under Local Law 51.
  staffedGarage(
    wireValue: 'staffed_garage',
    label: 'Staffed Garage',
    shortLabel: 'Garages',
    semanticsLabel: 'Staffed indoor parking garages',
  ),

  /// Weather-covered open NYC DOT / JCDecaux street shelters.
  coveredShelter(
    wireValue: 'covered_shelter',
    label: 'Covered Shelter',
    shortLabel: 'Shelters',
    semanticsLabel: 'Covered street bike shelters',
  );

  /// Creates a [SecurityTier] metadata entry.
  const SecurityTier({
    required this.wireValue,
    required this.label,
    required this.shortLabel,
    required this.semanticsLabel,
  });

  /// Canonical GeoJSON & analytics wire value.
  final String wireValue;

  /// Full human-readable tier label for badges and accessibility.
  final String label;

  /// Compact pill label for the secondary tier filter strip.
  final String shortLabel;

  /// Screen-reader announcement label.
  final String semanticsLabel;

  /// Parses [raw] into a [SecurityTier], returning `null` if unrecognized.
  static SecurityTier? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final tier in SecurityTier.values) {
      if (tier.wireValue == normalized) {
        return tier;
      }
    }
    return null;
  }

  /// Parses [raw] into a [SecurityTier], defaulting to [coveredShelter].
  static SecurityTier fromString(String? raw) {
    return tryParse(raw) ?? SecurityTier.coveredShelter;
  }
}

/// Normalized model for a NYC secure or covered bicycle parking location.
class SecureSpot {
  /// Stable unique identifier (e.g. `oonee-atlantic-terminal`, `dcwp-0365792-dca`).
  final String secureId;

  /// Human-readable facility name.
  final String name;

  /// Operating organization or agency (e.g. `Oonee`, `NYC DOT / JCDecaux`).
  final String operator;

  /// Security classification tier.
  final SecurityTier securityTier;

  /// Geographic latitude in decimal degrees.
  final double latitude;

  /// Geographic longitude in decimal degrees.
  final double longitude;

  /// Street address or cross-street location.
  final String address;

  /// NYC borough name, if available.
  final String? borough;

  /// NYC neighborhood name, if available.
  final String? neighborhood;

  /// Access model (`app_membership`, `paid_garage`, `public_open`, etc.).
  final String? accessType;

  /// Concise pricing summary shown in detail chips.
  final String? priceSummary;

  /// Hours of operation summary.
  final String? hours;

  /// Estimated bicycle space capacity, if known.
  final int? capacity;

  /// Contact phone number for commercial garages, if available.
  final String? contactPhone;

  /// Whether e-bikes are permitted (`null` when unverified).
  final bool? ebikeAllowed;

  /// Whether e-bike charging is available.
  final bool chargingAvailable;

  /// Optional external app/web URL for reservations or memberships.
  final String? bookingUrl;

  /// Provenance source identifier (`curated`, `dot_dimy_qyej`, `dcwp_w7w3_xahh`).
  final String? source;

  /// ISO-8601 date (`YYYY-MM-DD`) when the record was last verified.
  final String? lastVerified;

  /// Creates a [SecureSpot].
  const SecureSpot({
    required this.secureId,
    required this.name,
    required this.operator,
    required this.securityTier,
    required this.latitude,
    required this.longitude,
    required this.address,
    this.borough,
    this.neighborhood,
    this.accessType,
    this.priceSummary,
    this.hours,
    this.capacity,
    this.contactPhone,
    this.ebikeAllowed,
    this.chargingAvailable = false,
    this.bookingUrl,
    this.source,
    this.lastVerified,
  });

  /// Parses a [SecureSpot] from GeoJSON feature [json] properties and optional
  /// feature [geometry] coordinates fallback.
  factory SecureSpot.fromJson(
    Map<String, dynamic> json, {
    Map<String?, Object?>? geometry,
  }) {
    final parsedLat = _parseDouble(json['latitude']);
    final parsedLng = _parseDouble(json['longitude']);

    double? geomLat;
    double? geomLng;
    final rawCoords = geometry?['coordinates'];
    if (rawCoords is List && rawCoords.length >= 2) {
      geomLng = _parseDouble(rawCoords[0]);
      geomLat = _parseDouble(rawCoords[1]);
    }

    final secureId = _cleanString(json['secure_id']) ?? '';
    final tier = SecurityTier.fromString(
      _cleanString(json['security_tier']),
    );
    final name = _cleanString(json['name']) ?? tier.label;
    final operator = _cleanString(json['operator']) ?? 'NYC Facility';

    return SecureSpot(
      secureId: secureId,
      name: name,
      operator: operator,
      securityTier: tier,
      latitude: parsedLat ?? geomLat ?? 0.0,
      longitude: parsedLng ?? geomLng ?? 0.0,
      address: _cleanString(json['address']) ?? '',
      borough: _cleanString(json['borough']),
      neighborhood: _cleanString(json['neighborhood']),
      accessType: _cleanString(json['access_type']),
      priceSummary: _cleanString(json['price_summary']),
      hours: _cleanString(json['hours']),
      capacity: _parseInt(json['capacity']),
      contactPhone: _cleanString(json['contact_phone']),
      ebikeAllowed: _parseBool(json['ebike_allowed']),
      chargingAvailable: _parseBool(json['charging_available']) ?? false,
      bookingUrl: _cleanString(json['booking_url']),
      source: _cleanString(json['source']),
      lastVerified: _cleanString(json['last_verified']),
    );
  }

  /// Serializes this [SecureSpot] into a GeoJSON-compatible properties map.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'secure_id': secureId,
      'name': name,
      'operator': operator,
      'security_tier': securityTier.wireValue,
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      if (borough != null) 'borough': borough,
      if (neighborhood != null) 'neighborhood': neighborhood,
      if (accessType != null) 'access_type': accessType,
      if (priceSummary != null) 'price_summary': priceSummary,
      if (hours != null) 'hours': hours,
      if (capacity != null) 'capacity': capacity,
      if (contactPhone != null) 'contact_phone': contactPhone,
      if (ebikeAllowed != null) 'ebike_allowed': ebikeAllowed,
      'charging_available': chargingAvailable,
      if (bookingUrl != null) 'booking_url': bookingUrl,
      if (source != null) 'source': source,
      if (lastVerified != null) 'last_verified': lastVerified,
    };
  }

  /// Converts this [SecureSpot] into a [ParkingSpot] so shared helpers
  /// (`SpotDirectionsLauncher`, `StreetViewLauncher`, `SavedSpotsRepository`)
  /// work seamlessly.
  ParkingSpot toParkingSpot() {
    return ParkingSpot(
      borough: borough ?? 'NYC',
      boroughName: borough,
      siteId: secureId,
      rackType: RackType.other,
      latitude: latitude,
      longitude: longitude,
      ifoAddress: name,
      onStreet: address.isNotEmpty ? address : null,
      neighborhood: neighborhood,
      program: securityTier.label,
    );
  }

  static double? _parseDouble(Object? raw) {
    if (raw is num) {
      return raw.isFinite ? raw.toDouble() : null;
    }
    if (raw == null) return null;
    final parsed = double.tryParse(raw.toString().trim());
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }

  static int? _parseInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.isFinite ? raw.round() : null;
    if (raw == null) return null;
    final text = raw.toString().trim();
    return int.tryParse(text) ?? double.tryParse(text)?.round();
  }

  static bool? _parseBool(Object? raw) {
    if (raw is bool) return raw;
    if (raw == null) return null;
    final normalized = raw.toString().trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
      return true;
    }
    if (normalized == 'false' || normalized == '0' || normalized == 'no') {
      return false;
    }
    return null;
  }

  static String? _cleanString(Object? raw) {
    if (raw == null) return null;
    final trimmed = raw.toString().trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') {
      return null;
    }
    return trimmed;
  }
}
