import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:bikespotnyc/features/map/widgets/adaptive_fab.dart';
import 'package:bikespotnyc/features/map/widgets/spot_filter_bar.dart';
import 'package:bikespotnyc/features/spot_details/parking_spot_details.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' hide Element;
import 'package:geolocator/geolocator.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:provider/provider.dart';

/// Primary interactive map screen displaying NYC bicycle parking clusters.
class ParkingMapScreen extends StatefulWidget {
  /// Optional repository override for dependency injection and testing.
  final SpotsRepository? spotsRepository;

  /// Optional analytics override for dependency injection and testing.
  final AnalyticsService? analyticsService;

  /// Creates a [ParkingMapScreen].
  const ParkingMapScreen({
    super.key,
    this.spotsRepository,
    this.analyticsService,
  });

  @override
  State<ParkingMapScreen> createState() => _ParkingMapScreenState();
}

class _ParkingMapScreenState extends State<ParkingMapScreen> {
  static const String _spotsSourceId = 'spots';
  static const String _spotsSinglesLayerId = 'spots-singles';
  static const String _spotsSinglesHitLayerId = 'spots-singles-hit';
  static const List<Object> _isBikeCorralExpression = <Object>[
    'any',
    <Object>[
      '==',
      <Object>['get', 'program'],
      'Bike Corral',
    ],
    <Object>[
      '==',
      <Object>['get', 'racktype'],
      'Bike Corral',
    ],
  ];

  final GlobalKey _filterBarKey = GlobalKey();
  final mapbox.Position _nycCenter = mapbox.Position(-74.0060, 40.7128);
  late final SpotsRepository _spotsRepository;
  late final AnalyticsService _analyticsService;

  mapbox.MapboxMap? _mapboxMap;
  Position? _currentPosition;
  SpotFilter _activeFilter = SpotFilter.all;
  int _filterRequestToken = 0;
  double? _lastCompassMarginTop;
  bool _isLoading = true;
  StreamSubscription<Position>? _positionStreamSubscription;
  StreamSubscription<String>? _spotsUpdatedSubscription;

  @override
  void initState() {
    super.initState();
    const accessToken = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');
    mapbox.MapboxOptions.setAccessToken(accessToken);
    _spotsRepository =
        widget.spotsRepository ?? context.read<SpotsRepository>();
    _analyticsService =
        widget.analyticsService ?? context.read<AnalyticsService>();
    _setupLocation();
  }

  @override
  void dispose() {
    _spotsUpdatedSubscription?.cancel();
    _positionStreamSubscription?.cancel();
    _mapboxMap?.dispose();
    _mapboxMap = null;
    _lastCompassMarginTop = null;
    super.dispose();
  }

  Future<void> _setupLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('Location services are disabled.');
      return;
    }

    var permission = await Geolocator.checkPermission();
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
      debugPrint('Error getting current position: $e');
    }

    if (!mounted) return;
    _positionStreamSubscription = Geolocator.getPositionStream().listen(
      (position) {
        if (mounted) {
          setState(() {
            _currentPosition = position;
          });
        }
      },
      onError: (Object e) {
        debugPrint('Error receiving location update: $e');
      },
    );
  }

  void _centerOnUser() {
    final position = _currentPosition;
    final map = _mapboxMap;
    if (position != null && map != null) {
      map.flyTo(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position(position.longitude, position.latitude),
          ),
          zoom: 17.0,
        ),
        null,
      );
    }
  }

  void _navigateToDetails(ParkingSpot spot) {
    unawaited(_analyticsService.logParkingDetailsViewed(spot));

    final route = defaultTargetPlatform == TargetPlatform.iOS
        ? CupertinoPageRoute<void>(
            builder: (context) => ParkingSpotDetails(
              parkingSpot: spot,
              analyticsService: _analyticsService,
            ),
          )
        : MaterialPageRoute<void>(
            builder: (context) => ParkingSpotDetails(
              parkingSpot: spot,
              analyticsService: _analyticsService,
            ),
          );
    Navigator.push(context, route);
  }

  void _scheduleCompassMarginSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_syncCompassMargin());
    });
  }

  Future<void> _syncCompassMargin() async {
    if (!mounted) return;
    final map = _mapboxMap;
    if (map == null) return;

    final renderObject = _filterBarKey.currentContext?.findRenderObject();
    final filterBarHeight = renderObject is RenderBox && renderObject.hasSize
        ? renderObject.size.height
        : (defaultTargetPlatform == TargetPlatform.iOS ? 60.0 : 64.0);
    final topSafeInset = MediaQuery.paddingOf(context).top;

    // iOS Mapbox OrnamentsManager offsets margins from safeAreaLayoutGuide,
    // while Android offsets from the top edge of MapView.
    final targetMarginTop = defaultTargetPlatform == TargetPlatform.android
        ? topSafeInset + filterBarHeight + 8.0
        : filterBarHeight + 8.0;

    if (_lastCompassMarginTop == targetMarginTop) return;
    _lastCompassMarginTop = targetMarginTop;
    try {
      await map.compass.updateSettings(
        mapbox.CompassSettings(marginTop: targetMarginTop),
      );
    } catch (error) {
      debugPrint('Error updating compass margin: $error');
    }
  }

  Future<void> _onFilterSelected(SpotFilter filter) async {
    if (filter == _activeFilter) return;
    setState(() {
      _activeFilter = filter;
    });
    unawaited(_analyticsService.logMapFilterChanged(filter: filter.wireValue));
    await _applyFilterToMap(filter);
  }

  Future<void> _applyFilterToMap(SpotFilter filter) async {
    final requestToken = ++_filterRequestToken;
    try {
      final uri = await _spotsRepository.getGeoJsonUriForFilter(filter);
      final map = _mapboxMap;
      if (!mounted ||
          map == null ||
          requestToken != _filterRequestToken ||
          _activeFilter != filter) {
        return;
      }
      await map.setStyleSourceProperty(_spotsSourceId, 'data', uri);
    } catch (error) {
      debugPrint('Error applying spot filter ${filter.wireValue}: $error');
    }
  }

  Future<void> _onMapCreated(mapbox.MapboxMap mapboxMap) async {
    _mapboxMap = mapboxMap;
    mapboxMap.attribution.updateSettings(
      mapbox.AttributionSettings(enabled: false),
    );
    mapboxMap.scaleBar.updateSettings(mapbox.ScaleBarSettings(enabled: false));
    await _syncCompassMargin();
    if (!mounted || _mapboxMap == null) return;
    mapboxMap.location.updateSettings(
      mapbox.LocationComponentSettings(
        enabled: true,
        pulsingEnabled: true,
        showAccuracyRing: true,
      ),
    );
    await loadMarkers();
  }

  Future<void> _onMapIdle(mapbox.MapIdleEventData eventData) async {
    debugPrint('Map Idle');
  }

  @override
  Widget build(BuildContext context) {
    _scheduleCompassMarginSync();
    final mapWidget = mapbox.MapWidget(
      key: const ValueKey('mapboxMap'),
      styleUri: mapbox.MapboxStyles.MAPBOX_STREETS,
      viewport: mapbox.CameraViewportState(
        center: mapbox.Point(coordinates: _nycCenter),
        zoom: 12.0,
      ),
      onMapCreated: _onMapCreated,
      onMapIdleListener: _onMapIdle,
    );

    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;

    return Stack(
      children: [
        Scaffold(
          body: Stack(
            children: [
              mapWidget,
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: KeyedSubtree(
                    key: _filterBarKey,
                    child: SpotFilterBar(
                      selectedFilter: _activeFilter,
                      onFilterSelected: _onFilterSelected,
                    ),
                  ),
                ),
              ),
              if (isIOS) AdaptiveFab(onPressed: _centerOnUser),
            ],
          ),
          floatingActionButton: !isIOS
              ? AdaptiveFab(onPressed: _centerOnUser)
              : null,
        ),
        _buildLoadingIndicator(),
      ],
    );
  }

  /// Seeds or loads cached GeoJSON markers immediately, then syncs updates.
  Future<void> loadMarkers() async {
    if (!mounted || _mapboxMap == null) return;
    setState(() {
      _isLoading = true;
    });

    final initialFilter = _activeFilter;
    final initialUri = await _spotsRepository.getGeoJsonUriForFilter(
      initialFilter,
    );
    if (!mounted || _mapboxMap == null) return;

    await _mapboxMap!.addSource(
      mapbox.GeoJsonSource(id: _spotsSourceId, data: initialUri, cluster: true),
    );
    if (!mounted || _mapboxMap == null) return;

    await _mapboxMap!.addLayer(
      mapbox.CircleLayer(
        id: 'spots-cluster',
        sourceId: _spotsSourceId,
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
    if (!mounted || _mapboxMap == null) return;

    // Cluster count symbol
    await _mapboxMap!.addLayer(
      mapbox.SymbolLayer(
        id: 'spots-count',
        sourceId: _spotsSourceId,
        filter: ['has', 'point_count'],
        textFieldExpression: ['get', 'point_count'],
        textFont: ['DIN Offc Pro Medium', 'Arial Unicode MS Bold'],
        textSize: 12,
      ),
    );
    if (!mounted || _mapboxMap == null) return;

    // Unclustered points
    await _mapboxMap!.addLayer(
      mapbox.CircleLayer(
        id: _spotsSinglesLayerId,
        sourceId: _spotsSourceId,
        filter: [
          '!',
          ['has', 'point_count'],
        ],
        circleColorExpression: [
          'case',
          _isBikeCorralExpression,
          '#007A52',
          '#0056B3',
        ],
        circleRadiusExpression: ['case', _isBikeCorralExpression, 11.0, 8.0],
        circleStrokeWidth: 2.0,
        circleStrokeColor: Colors.white.toARGB32(),
      ),
    );
    if (!mounted || _mapboxMap == null) return;

    // Enlarged transparent hit target layer for accessible single-spot taps.
    await _mapboxMap!.addLayer(
      mapbox.CircleLayer(
        id: _spotsSinglesHitLayerId,
        sourceId: _spotsSourceId,
        filter: [
          '!',
          ['has', 'point_count'],
        ],
        circleRadius: defaultTargetPlatform == TargetPlatform.android
            ? 24.0
            : 22.0,
        circleOpacity: 0.0,
        circleStrokeOpacity: 0.0,
      ),
    );
    if (!mounted || _mapboxMap == null) return;

    _mapboxMap!.gestures.updateSettings(
      mapbox.GesturesSettings(
        rotateEnabled: true,
        doubleTapToZoomInEnabled: true,
        doubleTouchToZoomOutEnabled: true,
        quickZoomEnabled: true,
        pitchEnabled: false,
        pinchPanEnabled: true,
      ),
    );

    _mapboxMap!.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: _spotsSinglesHitLayerId),
        (feature, context) {
          if (!mounted) return;
          final parkingSpot = ParkingSpot.fromJson(feature.properties);
          _navigateToDetails(parkingSpot);
        },
      ),
      interactionID: 'single-spot-tap',
    );

    _mapboxMap!.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: 'spots-cluster'),
        (feature, context) async {
          final map = _mapboxMap;
          if (!mounted || map == null) return;

          final clusterId = feature.properties['cluster_id'];
          if (clusterId == null) return;

          final layer = await map.getLayer('spots-cluster');
          if (!mounted || _mapboxMap == null || layer is! mapbox.CircleLayer) {
            return;
          }

          layer.circleOpacityExpression = [
            'match',
            ['get', 'cluster_id'],
            clusterId,
            0.5,
            1,
          ];
          await map.updateLayer(layer);
          if (!mounted || _mapboxMap == null) return;

          final cameraState = await map.getCameraState();
          if (!mounted || _mapboxMap == null) return;

          final properties = feature.properties;
          final pointCount = properties['point_count'];
          final int? intPointCount = switch (pointCount) {
            int value => value,
            double value => value.toInt(),
            _ => null,
          };
          if (intPointCount != null && intPointCount > 0) {
            final geometry = feature.geometry as Map<String?, Object?>?;
            final coordinates = geometry?['coordinates'] as List?;
            final longitude = (coordinates?.first as num?)?.toDouble();
            final latitude = (coordinates?.last as num?)?.toDouble();

            if (latitude != null && longitude != null) {
              await map.flyTo(
                mapbox.CameraOptions(
                  center: mapbox.Point(
                    coordinates: mapbox.Position(longitude, latitude),
                  ),
                  zoom: cameraState.zoom + 3,
                ),
                null,
              );
            }
          }

          Future.delayed(const Duration(milliseconds: 500), () async {
            final activeMap = _mapboxMap;
            if (!mounted || activeMap == null) return;
            layer.circleOpacityExpression = [
              'match',
              ['get', 'cluster_id'],
              clusterId,
              1,
              1,
            ];
            try {
              await activeMap.updateLayer(layer);
            } catch (error) {
              debugPrint('Error restoring cluster opacity: $error');
            }
          });
        },
      ),
      interactionID: 'spots-cluster-tap',
    );

    await _spotsUpdatedSubscription?.cancel();
    _spotsUpdatedSubscription = _spotsRepository.onSpotsUpdated.listen((
      updatedUri,
    ) async {
      final map = _mapboxMap;
      if (!mounted || map == null) return;
      final activeFilter = _activeFilter;
      final requestToken = ++_filterRequestToken;
      try {
        final uriToApply = activeFilter == SpotFilter.all
            ? updatedUri
            : await _spotsRepository.getGeoJsonUriForFilter(activeFilter);
        final currentMap = _mapboxMap;
        if (!mounted ||
            currentMap == null ||
            requestToken != _filterRequestToken ||
            _activeFilter != activeFilter) {
          return;
        }
        await currentMap.setStyleSourceProperty(
          _spotsSourceId,
          'data',
          uriToApply,
        );
      } catch (error) {
        debugPrint('Error updating spots GeoJSON source: $error');
      }
    });

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    unawaited(_spotsRepository.syncRemoteSpotsInBackground());
  }

  Widget _buildLoadingIndicator() {
    return Visibility(visible: _isLoading, child: _buildLoading());
  }

  Widget _buildLoading() {
    return Stack(
      children: [
        ModalBarrier(
          color: Colors.black.withValues(alpha: 0.5),
          dismissible: false,
        ),
        Center(
          child: Semantics(
            container: true,
            liveRegion: true,
            label: 'Loading bicycle parking spots',
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
