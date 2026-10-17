import 'dart:async';
import 'dart:io';
import 'package:bikespotnyc/adaptive_fab.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' hide Element;
import 'package:geolocator/geolocator.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;

import 'api_service.dart';
import 'parking_spot_details.dart';
import 'parking_spot.dart';

class ParkingMapScreen extends StatefulWidget {
  const ParkingMapScreen({super.key});

  @override
  State<ParkingMapScreen> createState() => _ParkingMapScreenState();
}

class _ParkingMapScreenState extends State<ParkingMapScreen> {
  final ApiService _apiService = ApiService();
  mapbox.MapboxMap? _mapboxMap;
  final mapbox.Position _nycCenter = mapbox.Position(-74.0060, 40.7128);
  Position? _currentPosition;
  bool _isLoading = true;
  StreamSubscription<Position>? _positionStreamSubscription;

  @override
  void initState() {
    super.initState();
    _setupLocation();
  }

  @override
  void dispose() {
    _mapboxMap?.dispose();
    _positionStreamSubscription?.cancel();
    super.dispose();
  }

  Future<void> _setupLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('Location services are disabled.');
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        debugPrint('Location permissions are denied');
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      debugPrint('Location permissions are permanently denied.');
      return;
    }

    try {
      final position = await Geolocator.getCurrentPosition();
      if (mounted) {
        setState(() {
          _currentPosition = position;
        });
      }
    } catch (e) {
      debugPrint("Error getting current position: $e");
    }

    _positionStreamSubscription = Geolocator.getPositionStream().listen(
      (position) {
        if (mounted) {
          setState(() {
            _currentPosition = position;
          });
        }
      },
      onError: (e) {
        debugPrint("Error receiving location update: $e");
      },
    );
  }

  void _centerOnUser() {
    if (_currentPosition != null) {
      _mapboxMap?.flyTo(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position(
              _currentPosition!.longitude,
              _currentPosition!.latitude,
            ),
          ),
          zoom: 17.0,
        ),
        null,
      );
    }
  }

  void _navigateToDetails(ParkingSpot spot) {
    final route = Platform.isIOS
        ? CupertinoPageRoute(
            builder: (context) => ParkingSpotDetails(parkingSpot: spot),
          )
        : MaterialPageRoute(
            builder: (context) => ParkingSpotDetails(parkingSpot: spot),
          );
    Navigator.push(context, route);
  }

  Future<void> _onMapCreated(mapbox.MapboxMap mapboxMap) async {
    _mapboxMap = mapboxMap;
    mapboxMap.attribution.updateSettings(
      mapbox.AttributionSettings(enabled: false),
    );
    _mapboxMap!.scaleBar.updateSettings(
      mapbox.ScaleBarSettings(enabled: false),
    );
    if (Platform.isAndroid) {
      _mapboxMap!.compass.updateSettings(
        mapbox.CompassSettings(marginTop: 100),
      );
    }
    _mapboxMap?.location.updateSettings(
      mapbox.LocationComponentSettings(
        enabled: true,
        pulsingEnabled: true,
        showAccuracyRing: true,
      ),
    );
    loadMarkers();
  }

  Future<void> _onMapIdle(mapbox.MapIdleEventData eventData) async {
    print("Map Idle");
  }

  @override
  Widget build(BuildContext context) {
    const accessToken = String.fromEnvironment("MAPBOX_ACCESS_TOKEN");
    mapbox.MapboxOptions.setAccessToken(accessToken);

    final initialCamera = mapbox.CameraOptions(
      center: mapbox.Point(coordinates: _nycCenter),
      zoom: 12.0,
    );

    final mapWidget = mapbox.MapWidget(
      key: const ValueKey("mapboxMap"),
      styleUri: mapbox.MapboxStyles.MAPBOX_STREETS,
      viewport: mapbox.CameraViewportState(
        center: mapbox.Point(coordinates: _nycCenter),
        zoom: 12.0,
      ),
      onMapCreated: _onMapCreated,
      onMapIdleListener: _onMapIdle,
    );

    return Scaffold(
      body: Stack(
        children: [
          mapWidget,
          if (Platform.isIOS) AdaptiveFab(onPressed: _centerOnUser),
          _buildLoadingIndicator(),
        ],
      ),
      floatingActionButton: !Platform.isIOS
          ? AdaptiveFab(onPressed: _centerOnUser)
          : null,
    );
  }

  void loadMarkers() async {
    setState(() {
      // Show loading indicator
      _isLoading = true;
    });

    var data = await _apiService.getGeoJsonUri();
    await _mapboxMap!.style.addSource(
      mapbox.GeoJsonSource(id: "spots", data: data, cluster: true),
    );
    await _mapboxMap!.style.addLayer(
      mapbox.CircleLayer(
        id: "spots-cluster",
        sourceId: "spots",
        filter: ['has', 'point_count'],
        circleColorExpression: [
          'step',
          ['get', 'point_count'],
          '#B4E1D7',
          100,
          '#82C3C0',
          750,
          '#4D8EA6',
        ],
        circleRadiusExpression: [
          'step',
          ['get', 'point_count'],
          20,
          100,
          30,
          750,
          40,
        ],
      ),
    );

    // Cluster count symbol
    await _mapboxMap!.style.addLayer(
      mapbox.SymbolLayer(
        id: 'spots-count',
        sourceId: 'spots',
        filter: ['has', 'point_count'],
        textFieldExpression: ['get', 'point_count'],
        textFont: ['DIN Offc Pro Medium', 'Arial Unicode MS Bold'],
        textSize: 12,
      ),
    );
    // Unclustered points
    await _mapboxMap!.style.addLayer(
      mapbox.CircleLayer(
        id: 'spots-singles',
        sourceId: 'spots',
        filter: [
          '!',
          ['has', 'point_count'],
        ],
        circleColor: Colors.blue.toARGB32(),
        circleRadius: 8,
        circleStrokeWidth: 2,
        circleStrokeColor: const Color.fromARGB(255, 0, 0, 0).toARGB32(),
      ),
    );
    _mapboxMap!.gestures.updateSettings(
      mapbox.GesturesSettings(
        rotateEnabled: false,
        doubleTapToZoomInEnabled: false,
        doubleTouchToZoomOutEnabled: false,
        quickZoomEnabled: false,
        pitchEnabled: false,
        pinchPanEnabled: false,
      ),
    );
    _mapboxMap!.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: 'spots-singles'),
        (feature, context) {
          // Handle tap when a feature
          // from "polygons" is tapped.
          final properties = feature.properties;
          final parkingSpot = ParkingSpot.fromJson(properties);
          _navigateToDetails(parkingSpot);
        },
      ),
      interactionID: "single-spot-tap",
    );
    _mapboxMap!.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: 'spots-cluster'),
        (feature, context) async {
          var layer =
              await _mapboxMap!.style.getLayer('spots-cluster')
                  as mapbox.CircleLayer;
          layer.circleOpacityExpression = [
            'match',
            ['get', 'cluster_id'],
            feature.properties['cluster_id']!,
            0.5,
            1,
          ];
          _mapboxMap!.style.updateLayer(layer);

          var currentCamera = _mapboxMap!.getCameraState();
          var currentZoom = await currentCamera.then((value) => value.zoom);
          // Handle tap when a feature
          // from "polygons" is tapped.
          final properties = feature.properties;
          final pointCount = properties['point_count'];
          int? intPointCount;
          if (pointCount is int) {
            intPointCount = pointCount;
          } else if (pointCount is double) {
            intPointCount = (pointCount).toInt();
          }
          if (intPointCount != null && intPointCount > 0) {
            final geometry = feature.geometry as Map<String?, Object?>?;

            final coordinates = geometry?['coordinates'] as List?;
            final longitude = coordinates?.first as double?;
            final latitude = coordinates?.last as double?;

            if (latitude == null || longitude == null) {
              return;
            }

            _mapboxMap?.flyTo(
              mapbox.CameraOptions(
                center: mapbox.Point(
                  coordinates: mapbox.Position(longitude, latitude),
                ),
                zoom: currentZoom + 3,
              ),
              null,
            );
          }
          Future.delayed(const Duration(milliseconds: 500), () {
            layer.circleOpacityExpression = [
              'match',
              ['get', 'cluster_id'],
              feature.properties['cluster_id']!,
              1,
              1,
            ];
            _mapboxMap!.style.updateLayer(layer);
          });
        },
      ),
      interactionID: "spots-cluster-tap",
    );

    setState(() {
      _isLoading = false;
    });
  }

  Widget _buildLoadingIndicator() {
    return Visibility(visible: _isLoading, child: _buildLoading());
  }

  Widget _buildLoading() {
    return Stack(
      children: [
        ModalBarrier(color: Colors.black.withOpacity(0.5), dismissible: false),
        const Center(child: CircularProgressIndicator()),
      ],
    );
  }
}
