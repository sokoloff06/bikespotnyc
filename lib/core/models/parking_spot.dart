import 'rack_type.dart';

/// Represents a NYC bicycle parking spot parsed from GeoJSON properties.
class ParkingSpot {
  /// NYC borough name where the rack is located.
  final String borough;

  /// Unique site identifier from the NYC bike parking dataset.
  final String siteId;

  /// Parsed bicycle rack type.
  final RackType rackType;

  /// Geographic latitude in decimal degrees.
  final double latitude;

  /// Geographic longitude in decimal degrees.
  final double longitude;

  /// Creates a [ParkingSpot].
  const ParkingSpot({
    required this.borough,
    required this.siteId,
    required this.rackType,
    required this.latitude,
    required this.longitude,
  });

  /// Creates a [ParkingSpot] from GeoJSON feature [json] properties.
  factory ParkingSpot.fromJson(Map<String, dynamic> json) {
    return ParkingSpot(
      borough: json['borough']?.toString() ?? '',
      siteId: json['site_id']?.toString() ?? '',
      rackType: RackType.fromString(json['racktype']?.toString() ?? ''),
      latitude: double.tryParse('${json['latitude'] ?? 0}') ?? 0.0,
      longitude: double.tryParse('${json['longitude'] ?? 0}') ?? 0.0,
    );
  }
}
