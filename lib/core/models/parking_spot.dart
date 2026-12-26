import 'rack_type.dart';

/// Represents a NYC bicycle parking spot parsed from GeoJSON properties.
class ParkingSpot {
  /// NYC borough code or name where the rack is located.
  final String borough;

  /// Unique site identifier from the NYC bike parking dataset.
  final String siteId;

  /// Parsed bicycle rack type.
  final RackType rackType;

  /// Geographic latitude in decimal degrees.
  final double latitude;

  /// Geographic longitude in decimal degrees.
  final double longitude;

  /// Nearby "in front of" street address (`ifoaddress`), if available.
  final String? ifoAddress;

  /// Primary street name (`onstreet`), if available.
  final String? onStreet;

  /// Cross-street start (`fromstreet`), if available.
  final String? fromStreet;

  /// Cross-street end (`tostreet`), if available.
  final String? toStreet;

  /// Cardinal side of street (`side_of_st`), e.g. `N`, `S`, `E`, `W`.
  final String? sideOfStreet;

  /// NYC Neighborhood Tabulation Area name (`ntaname`), if available.
  final String? neighborhood;

  /// Full NYC borough name (`boroname`), if available.
  final String? boroughName;

  /// NYC DOT program label (`program`), e.g. `Bike Corral` or `Bike Racks`.
  final String? program;

  /// Installation date string (`date_inst`), e.g. `2022/12/20`.
  final String? dateInstalled;

  /// Creates a [ParkingSpot].
  const ParkingSpot({
    required this.borough,
    required this.siteId,
    required this.rackType,
    required this.latitude,
    required this.longitude,
    this.ifoAddress,
    this.onStreet,
    this.fromStreet,
    this.toStreet,
    this.sideOfStreet,
    this.neighborhood,
    this.boroughName,
    this.program,
    this.dateInstalled,
  });

  /// Creates a [ParkingSpot] from GeoJSON feature [json] properties and
  /// optional feature [geometry] coordinates fallback.
  factory ParkingSpot.fromJson(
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

    return ParkingSpot(
      borough: _cleanString(json['borough']) ?? '',
      siteId: _cleanString(json['site_id']) ?? '',
      rackType: RackType.fromString(_cleanString(json['racktype']) ?? ''),
      latitude: parsedLat ?? geomLat ?? 0.0,
      longitude: parsedLng ?? geomLng ?? 0.0,
      ifoAddress: _cleanString(json['ifoaddress']),
      onStreet: _cleanString(json['onstreet']),
      fromStreet: _cleanString(json['fromstreet']),
      toStreet: _cleanString(json['tostreet']),
      sideOfStreet: _cleanString(json['side_of_st']),
      neighborhood: _cleanString(json['ntaname']),
      boroughName: _cleanString(json['boroname']),
      program: _cleanString(json['program']),
      dateInstalled: _cleanString(json['date_inst']),
    );
  }

  /// Serializes this [ParkingSpot] into a GeoJSON-compatible properties map.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'borough': borough,
      'site_id': siteId,
      'racktype': rackType.displayName,
      'latitude': latitude,
      'longitude': longitude,
      if (ifoAddress != null) 'ifoaddress': ifoAddress,
      if (onStreet != null) 'onstreet': onStreet,
      if (fromStreet != null) 'fromstreet': fromStreet,
      if (toStreet != null) 'tostreet': toStreet,
      if (sideOfStreet != null) 'side_of_st': sideOfStreet,
      if (neighborhood != null) 'ntaname': neighborhood,
      if (boroughName != null) 'boroname': boroughName,
      if (program != null) 'program': program,
      if (dateInstalled != null) 'date_inst': dateInstalled,
    };
  }

  static double? _parseDouble(Object? raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    if (raw == null) {
      return null;
    }
    return double.tryParse(raw.toString().trim());
  }

  static String? _cleanString(Object? raw) {
    if (raw == null) {
      return null;
    }
    final trimmed = raw.toString().trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') {
      return null;
    }
    return trimmed;
  }
}
