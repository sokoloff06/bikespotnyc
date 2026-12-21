import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/local_geojson_server.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:bikespotnyc/features/att/att_prompt_service.dart';
import 'package:bikespotnyc/features/map/widgets/adaptive_fab.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
import 'package:bikespotnyc/features/map/widgets/map_status_banner.dart';
import 'package:bikespotnyc/features/map/widgets/map_zoom_controls.dart';
import 'package:bikespotnyc/features/map/widgets/spot_filter_bar.dart';
import 'package:bikespotnyc/features/saved_spots/saved_spots_repository.dart';
import 'package:bikespotnyc/features/saved_spots/widgets/saved_spots_sheet.dart';
import 'package:bikespotnyc/features/search/destination_search_service.dart';
import 'package:bikespotnyc/features/search/incoming_destination_bridge.dart';
import 'package:bikespotnyc/features/search/widgets/destination_search_sheet.dart';
import 'package:bikespotnyc/features/search/widgets/map_search_bar.dart';
import 'package:bikespotnyc/features/spot_details/spot_directions_launcher.dart';
import 'package:bikespotnyc/features/spot_details/street_view_launcher.dart';
import 'package:bikespotnyc/features/spot_details/widgets/spot_details_sheet.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' hide Element;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:provider/provider.dart';

/// Primary interactive map screen displaying NYC bicycle parking clusters.
class ParkingMapScreen extends StatefulWidget {
  /// Soft white halo stroke applied to clustered circles and single pins.
  static const Color clusterHaloColor = MapOverlayStyle.clusterHaloColor;

  /// High-contrast slate ink applied to cluster count labels (`>= 7.2:1`).
  static const Color clusterCountTextColor =
      MapOverlayStyle.clusterCountTextColor;

  /// Soft coastal mint cluster fill (`< 100` spots).
  static const Color clusterSmallColor = MapOverlayStyle.clusterSmallColor;

  /// Soft coastal teal cluster fill (`100 - 749` spots).
  static const Color clusterMediumColor = MapOverlayStyle.clusterMediumColor;

  /// Soft coastal slate-blue cluster fill (`750+` spots).
  static const Color clusterLargeColor = MapOverlayStyle.clusterLargeColor;

  /// Calm brand blue fill for unclustered sidewalk rack pins.
  static const Color singleRackColor = MapOverlayStyle.brandBlue;

  /// Calm sage-emerald fill for unclustered Bike Corral pins.
  static const Color singleCorralColor = MapOverlayStyle.corralGreen;

  /// Resolves the Mapbox style URI for the given platform [brightness].
  static String styleUriForBrightness(Brightness brightness) {
    return brightness == Brightness.dark
        ? mapbox.MapboxStyles.DARK
        : mapbox.MapboxStyles.MAPBOX_STREETS;
  }

  /// Optional repository override for dependency injection and testing.
  final SpotsRepository? spotsRepository;

  /// Optional analytics override for dependency injection and testing.
  final AnalyticsService? analyticsService;

  /// Optional ATT timing service override for dependency injection and testing.
  final AttPromptService? attPromptService;

  /// Optional saved spots repository override for dependency injection and testing.
  final SavedSpotsRepository? savedSpotsRepository;

  /// Optional destination search service override for dependency injection and testing.
  final DestinationSearchService? destinationSearchService;

  /// Optional map widget builder override for headless widget testing.
  final WidgetBuilder? mapWidgetBuilder;

  /// Initial loading overlay state (overridable for widget testing).
  final bool initialLoading;

  /// Whether to skip native platform SDK/location setup (for widget tests).
  final bool skipPlatformInit;

  /// Optional pre-selected spot for widget testing.
  @visibleForTesting
  final ParkingSpot? initialSelectedSpot;

  /// Optional hook exposing the spot-selection callback for widget testing.
  @visibleForTesting
  final void Function(ValueSetter<ParkingSpot> selectSpot)? onSpotSelectorReady;

  /// Optional hook exposing the created [mapbox.MapboxMap] for driver tooling.
  @visibleForTesting
  final ValueChanged<mapbox.MapboxMap>? onMapReady;

  /// Forces a TextureView surface on Android (used for driver screenshots).
  @visibleForTesting
  final bool androidTextureView;

  /// Creates a [ParkingMapScreen].
  const ParkingMapScreen({
    super.key,
    this.spotsRepository,
    this.analyticsService,
    this.attPromptService,
    this.savedSpotsRepository,
    this.destinationSearchService,
    this.mapWidgetBuilder,
    this.initialLoading = true,
    this.skipPlatformInit = false,
    this.initialSelectedSpot,
    this.onSpotSelectorReady,
    this.onMapReady,
    this.androidTextureView = false,
  });

  @override
  State<ParkingMapScreen> createState() => _ParkingMapScreenState();
}

class _ParkingMapScreenState extends State<ParkingMapScreen> {
  static const String _spotsSourceId = 'spots';
  static const String _spotsClusterLayerId = 'spots-cluster';
  static const String _spotsCountLayerId = 'spots-count';
  static const String _spotsSinglesLayerId = 'spots-singles';
  static const String _savedSpotsSourceId = 'saved-spots';
  static const String _savedSpotsRingLayerId = 'saved-spots-ring';
  static const String _destinationSourceId = 'destination-pin';
  static const String _destinationPinLayerId = 'destination-pin-layer';
  static const String _clusterTapInteractionId = 'spots-cluster-tap';
  static const String _singleSpotTapInteractionId = 'single-spot-tap';
  static const double _minZoom = 0.0;
  static const double _maxZoom = 22.0;
  static const Color _savedRingColor = Color(0xFFD97706);
  static const Color _destinationPinColor = Color(0xFFDC2626);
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

  final GlobalKey _headerOverlayKey = GlobalKey();
  final GlobalKey _topOverlayKey = GlobalKey();
  final GlobalKey _detailsSheetKey = GlobalKey();
  final FocusScopeNode _mapFocusScopeNode = FocusScopeNode();
  final mapbox.Position _nycCenter = mapbox.Position(-74.0060, 40.7128);
  final LocalGeoJsonServer _localGeoJsonServer = LocalGeoJsonServer();
  late final SpotsRepository _spotsRepository;
  late final AnalyticsService _analyticsService;
  AttPromptService? _attPromptService;
  late final SavedSpotsRepository _savedSpotsRepository;
  late final bool _ownsSavedSpotsRepository;
  late final DestinationSearchService _destinationSearchService;
  IncomingDestinationBridge? _incomingDestinationBridge;

  mapbox.MapboxMap? _mapboxMap;
  Position? _currentPosition;
  String? _locationUnavailableMessage;
  String? _statusMessage;
  Timer? _statusBannerTimer;
  SpotFilter _activeFilter = SpotFilter.all;
  ParkingSpot? _selectedSpot;
  DestinationResult? _activeDestination;
  double _detailsSheetHeight = 0.0;
  double _topOverlayHeight = 0.0;
  int _filterRequestToken = 0;
  double? _lastCompassMarginTop;
  String? _initialStyleUri;
  String? _activeStyleUri;
  Future<void>? _installingLayersFuture;
  bool _initialCameraVerified = false;
  Timer? _styleLoadFallbackTimer;
  late bool _isLoading;
  StreamSubscription<Position>? _positionStreamSubscription;
  StreamSubscription<String>? _spotsUpdatedSubscription;

  @override
  void initState() {
    super.initState();
    _isLoading = widget.initialLoading;
    _selectedSpot = widget.initialSelectedSpot;
    _spotsRepository =
        widget.spotsRepository ?? context.read<SpotsRepository>();
    _analyticsService =
        widget.analyticsService ?? context.read<AnalyticsService>();
    _attPromptService = _resolveAttPromptService();
    final (savedRepo, ownsSavedRepo) = _resolveSavedSpotsRepository();
    _savedSpotsRepository = savedRepo;
    _ownsSavedSpotsRepository = ownsSavedRepo;
    _savedSpotsRepository.addListener(_onSavedSpotsChanged);
    unawaited(_savedSpotsRepository.load());
    _destinationSearchService = _resolveDestinationSearchService();
    widget.onSpotSelectorReady?.call(_selectSpot);
    if (!widget.skipPlatformInit) {
      const accessToken = String.fromEnvironment('MAPBOX_ACCESS_TOKEN');
      mapbox.MapboxOptions.setAccessToken(accessToken);
      _incomingDestinationBridge = IncomingDestinationBridge(
        onIncomingDestination: (raw) =>
            unawaited(_handleIncomingDestination(raw)),
      );
      unawaited(_incomingDestinationBridge!.start());
      _setupLocation();
    }
  }

  AttPromptService? _resolveAttPromptService() {
    if (widget.attPromptService != null) return widget.attPromptService;
    try {
      return context.read<AttPromptService>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  (SavedSpotsRepository, bool) _resolveSavedSpotsRepository() {
    if (widget.savedSpotsRepository != null) {
      return (widget.savedSpotsRepository!, false);
    }
    try {
      return (context.read<SavedSpotsRepository>(), false);
    } on ProviderNotFoundException {
      return (SavedSpotsRepository(), true);
    }
  }

  DestinationSearchService _resolveDestinationSearchService() {
    if (widget.destinationSearchService != null) {
      return widget.destinationSearchService!;
    }
    try {
      return context.read<DestinationSearchService>();
    } on ProviderNotFoundException {
      return DestinationSearchService(spotsRepository: _spotsRepository);
    }
  }

  void _onSavedSpotsChanged() {
    if (!mounted) return;
    setState(() {});
    unawaited(_syncSavedSpotsLayer());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = MapOverlayStyle.isDark(context)
        ? Brightness.dark
        : Brightness.light;
    final targetStyleUri = ParkingMapScreen.styleUriForBrightness(brightness);
    _initialStyleUri ??= targetStyleUri;

    if (_activeStyleUri == null) {
      _activeStyleUri = targetStyleUri;
    } else if (_activeStyleUri != targetStyleUri) {
      _activeStyleUri = targetStyleUri;
      if (_mapboxMap != null) {
        unawaited(_reloadStyle(targetStyleUri));
      }
    }
  }

  @override
  void dispose() {
    _styleLoadFallbackTimer?.cancel();
    _styleLoadFallbackTimer = null;
    _statusBannerTimer?.cancel();
    _statusBannerTimer = null;
    _spotsUpdatedSubscription?.cancel();
    _positionStreamSubscription?.cancel();
    _incomingDestinationBridge?.dispose();
    _savedSpotsRepository.removeListener(_onSavedSpotsChanged);
    if (_ownsSavedSpotsRepository) {
      _savedSpotsRepository.dispose();
    }
    _mapFocusScopeNode.dispose();
    unawaited(_localGeoJsonServer.dispose());
    _mapboxMap?.dispose();
    _mapboxMap = null;
    _lastCompassMarginTop = null;
    super.dispose();
  }

  void _showStatusMessage(String message) {
    _statusBannerTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
    });
    final accessibleNav = MediaQuery.maybeAccessibleNavigationOf(context) ?? false;
    if (!accessibleNav) {
      _statusBannerTimer = Timer(const Duration(seconds: 7), () {
        if (!mounted) return;
        setState(() {
          _statusMessage = null;
        });
      });
    }
  }

  void _dismissStatusMessage() {
    _statusBannerTimer?.cancel();
    _statusBannerTimer = null;
    if (_statusMessage != null && mounted) {
      setState(() {
        _statusMessage = null;
      });
    }
  }

  Future<void> _setupLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('Location services are disabled.');
        _locationUnavailableMessage =
            'Location services are disabled. Enable location to center the map.';
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint('Location permissions are denied');
          _locationUnavailableMessage =
              'Location permission was denied. Enable access to center the map.';
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Location permissions are permanently denied.');
        _locationUnavailableMessage =
            'Location permission is disabled. Enable access in settings.';
        return;
      }

      try {
        final position = await Geolocator.getCurrentPosition();
        if (mounted) {
          setState(() {
            _currentPosition = position;
            _locationUnavailableMessage = null;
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
              _locationUnavailableMessage = null;
            });
          }
        },
        onError: (Object e) {
          debugPrint('Error receiving location update: $e');
        },
      );
    } finally {
      // Never request iOS ATT concurrently with the Location system dialog.
      if (mounted) {
        unawaited(_attPromptService?.onLocationFlowCompleted());
      }
    }
  }

  void _centerOnUser() {
    final position = _currentPosition;
    final map = _mapboxMap;
    if (position != null && map != null) {
      _dismissStatusMessage();
      map.flyTo(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position(position.longitude, position.latitude),
          ),
          zoom: 17.0,
        ),
        null,
      );
      return;
    }

    _showStatusMessage(
      _locationUnavailableMessage ??
          'Current location is not available yet. Try again shortly.',
    );
  }

  Future<void> _zoomBy(double delta) async {
    final map = _mapboxMap;
    if (map == null) return;
    try {
      final cameraState = await map.getCameraState();
      if (!mounted || _mapboxMap == null) return;
      final targetZoom = (cameraState.zoom + delta).clamp(_minZoom, _maxZoom);
      await map.easeTo(
        mapbox.CameraOptions(zoom: targetZoom),
        mapbox.MapAnimationOptions(duration: 250),
      );
    } catch (error) {
      debugPrint('Error adjusting map zoom: $error');
    }
  }

  void _selectSpot(ParkingSpot spot) {
    unawaited(_analyticsService.logParkingDetailsViewed(spot));
    unawaited(_attPromptService?.onSpotSelected());
    if (!mounted) return;
    setState(() {
      _selectedSpot = spot;
    });
    unawaited(_updateSelectedSpotHighlight(spot.siteId));
  }

  Future<void> _toggleSavedSpot(ParkingSpot spot) async {
    final nowSaved = await _savedSpotsRepository.toggleSpot(spot);
    unawaited(
      _analyticsService.logSpotSavedToggled(
        spot,
        isSaved: nowSaved,
        savedCount: _savedSpotsRepository.count,
      ),
    );
  }

  Future<void> _handleIncomingDestination(String rawPayload) async {
    final matches = await _destinationSearchService.resolveSharedInput(
      rawPayload,
      proximityLat: _currentPosition?.latitude,
      proximityLng: _currentPosition?.longitude,
    );
    if (!mounted) return;
    if (matches.isEmpty) {
      _showStatusMessage(
        'Could not locate that shared destination in NYC. Try searching by street.',
      );
      return;
    }
    final top = matches.first;
    unawaited(_destinationSearchService.addRecentDestination(top));
    unawaited(
      _analyticsService.logDestinationSearched(
        source: 'share_intent',
        resultType: top.resultType,
      ),
    );
    _applyDestination(top);
  }

  void _applyDestination(DestinationResult destination) {
    if (!mounted) return;
    setState(() {
      _activeDestination = destination;
      _selectedSpot = null;
      _detailsSheetHeight = 0.0;
    });
    unawaited(_updateSelectedSpotHighlight(null));
    unawaited(_syncDestinationLayer());
    final map = _mapboxMap;
    if (map != null) {
      unawaited(
        map.flyTo(
          mapbox.CameraOptions(
            center: mapbox.Point(
              coordinates: mapbox.Position(
                destination.longitude,
                destination.latitude,
              ),
            ),
            zoom: 16.5,
          ),
          mapbox.MapAnimationOptions(duration: 500),
        ),
      );
    }
  }

  void _clearDestination() {
    if (_activeDestination == null || !mounted) return;
    setState(() {
      _activeDestination = null;
    });
    unawaited(_syncDestinationLayer());
  }

  void _openDestinationSearch() {
    unawaited(
      DestinationSearchSheet.show(
        context,
        searchService: _destinationSearchService,
        analytics: _analyticsService,
        proximityLat: _currentPosition?.latitude,
        proximityLng: _currentPosition?.longitude,
        onDestinationSelected: _applyDestination,
      ),
    );
  }

  void _openSavedSpots() {
    unawaited(
      SavedSpotsSheet.show(
        context,
        repository: _savedSpotsRepository,
        userLatitude: _currentPosition?.latitude,
        userLongitude: _currentPosition?.longitude,
        onSpotSelected: (spot) {
          _selectSpot(spot);
          final map = _mapboxMap;
          if (map != null) {
            unawaited(
              map.flyTo(
                mapbox.CameraOptions(
                  center: mapbox.Point(
                    coordinates: mapbox.Position(spot.longitude, spot.latitude),
                  ),
                  zoom: 17.5,
                ),
                mapbox.MapAnimationOptions(duration: 450),
              ),
            );
          }
        },
        onNavigatePressed: (spot) => SpotDirectionsLauncher.launchDirections(
          context,
          spot: spot,
          analytics: _analyticsService,
          onErrorMessage: _showStatusMessage,
        ),
        onRemovePressed: (spot) => unawaited(_toggleSavedSpot(spot)),
      ),
    );
  }

  String _emptyGeoJson() =>
      '{"type":"FeatureCollection","features":[]}';

  String _destinationGeoJson() {
    final dest = _activeDestination;
    if (dest == null) return _emptyGeoJson();
    return jsonEncode(<String, dynamic>{
      'type': 'FeatureCollection',
      'features': <Map<String, dynamic>>[
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <double>[dest.longitude, dest.latitude],
          },
          'properties': <String, dynamic>{'title': dest.title},
        },
      ],
    });
  }

  Future<void> _syncSavedSpotsLayer() async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    try {
      final exists = await map.styleSourceExists(_savedSpotsSourceId);
      if (!exists || !mounted || _mapboxMap == null) return;
      await map.setStyleSourceProperty(
        _savedSpotsSourceId,
        'data',
        _savedSpotsRepository.toGeoJsonString(),
      );
    } catch (error) {
      debugPrint('Error updating saved spots ring source: $error');
    }
  }

  Future<void> _syncDestinationLayer() async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    try {
      final exists = await map.styleSourceExists(_destinationSourceId);
      if (!exists || !mounted || _mapboxMap == null) return;
      await map.setStyleSourceProperty(
        _destinationSourceId,
        'data',
        _destinationGeoJson(),
      );
    } catch (error) {
      debugPrint('Error updating destination pin source: $error');
    }
  }

  void _dismissSelectedSpot() {
    if (_selectedSpot == null || !mounted) return;
    setState(() {
      _selectedSpot = null;
      _detailsSheetHeight = 0.0;
    });
    unawaited(_updateSelectedSpotHighlight(null));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mapFocusScopeNode.canRequestFocus) {
        _mapFocusScopeNode.requestFocus();
      }
    });
  }

  Future<void> _updateSelectedSpotHighlight(String? selectedSiteId) async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    try {
      final exists = await map.styleLayerExists(_spotsSinglesLayerId);
      if (!mounted || !exists || _mapboxMap == null) return;
      await map.setStyleLayerProperty(
        _spotsSinglesLayerId,
        'circle-radius',
        _singlesRadiusExpression(selectedSiteId),
      );
      await map.setStyleLayerProperty(
        _spotsSinglesLayerId,
        'circle-stroke-width',
        _singlesStrokeWidthProperty(selectedSiteId),
      );
    } catch (error) {
      debugPrint('Error highlighting selected spot: $error');
    }
  }

  List<Object> _singlesRadiusExpression(String? selectedSiteId) {
    final baseExpression = <Object>[
      'case',
      _isBikeCorralExpression,
      10.5,
      7.5,
    ];
    if (selectedSiteId == null || selectedSiteId.isEmpty) {
      return baseExpression;
    }
    return <Object>[
      'case',
      <Object>[
        '==',
        <Object>['get', 'site_id'],
        selectedSiteId,
      ],
      <Object>['case', _isBikeCorralExpression, 13.5, 10.5],
      baseExpression,
    ];
  }

  Object _singlesStrokeWidthProperty(String? selectedSiteId) {
    if (selectedSiteId == null || selectedSiteId.isEmpty) {
      return 2.0;
    }
    return <Object>[
      'case',
      <Object>[
        '==',
        <Object>['get', 'site_id'],
        selectedSiteId,
      ],
      3.5,
      2.0,
    ];
  }

  void _schedulePostFrameSyncs() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_syncCompassMargin());
      _syncOverlayHeights();
    });
  }

  void _syncOverlayHeights() {
    if (!mounted) return;
    var nextSheetHeight = _detailsSheetHeight;
    if (_selectedSpot == null) {
      nextSheetHeight = 0.0;
    } else {
      final sheetRender = _detailsSheetKey.currentContext?.findRenderObject();
      if (sheetRender is RenderBox && sheetRender.hasSize) {
        nextSheetHeight = sheetRender.size.height;
      }
    }

    var nextTopHeight = _topOverlayHeight;
    final topRender = _topOverlayKey.currentContext?.findRenderObject();
    if (topRender is RenderBox && topRender.hasSize) {
      nextTopHeight = topRender.size.height;
    }

    if ((_detailsSheetHeight - nextSheetHeight).abs() > 0.5 ||
        (_topOverlayHeight - nextTopHeight).abs() > 0.5) {
      setState(() {
        _detailsSheetHeight = nextSheetHeight;
        _topOverlayHeight = nextTopHeight;
      });
    }
  }

  Future<void> _syncCompassMargin() async {
    if (!mounted) return;
    final map = _mapboxMap;
    if (map == null) return;

    final renderObject = _headerOverlayKey.currentContext?.findRenderObject();
    final headerHeight = renderObject is RenderBox && renderObject.hasSize
        ? renderObject.size.height
        : (defaultTargetPlatform == TargetPlatform.iOS ? 112.0 : 120.0);
    final topSafeInset = MediaQuery.paddingOf(context).top;

    // iOS Mapbox OrnamentsManager offsets margins from safeAreaLayoutGuide,
    // while Android offsets from the top edge of MapView.
    final targetMarginTop = defaultTargetPlatform == TargetPlatform.android
        ? topSafeInset + headerHeight + 8.0
        : headerHeight + 8.0;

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

  Future<String> _resolveMapSourceUri(String uri) {
    if (widget.skipPlatformInit) {
      return Future<String>.value(uri);
    }
    return _localGeoJsonServer.resolveFileUri(uri);
  }

  Future<void> _applyFilterToMap(SpotFilter filter) async {
    final requestToken = ++_filterRequestToken;
    try {
      final rawUri = await _spotsRepository.getGeoJsonUriForFilter(filter);
      final uri = await _resolveMapSourceUri(rawUri);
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
      if (mounted &&
          requestToken == _filterRequestToken &&
          _activeFilter == filter) {
        _showStatusMessage(
          'Unable to update bike parking filter. Please try again.',
        );
      }
    }
  }

  Future<void> _reloadStyle(String styleUri) async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    try {
      await map.loadStyleURI(styleUri);
      if (!mounted || _mapboxMap == null) return;
      await _installSpotsLayersIfNeeded();
    } catch (error) {
      debugPrint('Error reloading map style: $error');
    }
  }

  Future<void> _onStyleLoaded(mapbox.StyleLoadedEventData eventData) async {
    _styleLoadFallbackTimer?.cancel();
    _styleLoadFallbackTimer = null;
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    if (!_initialCameraVerified) {
      _initialCameraVerified = true;
      try {
        final cam = await map.getCameraState();
        if (!mounted || _mapboxMap == null) return;
        if (cam.zoom < 8.0) {
          await map.setCamera(
            mapbox.CameraOptions(
              center: mapbox.Point(coordinates: _nycCenter),
              zoom: 12.0,
            ),
          );
        }
      } catch (error) {
        debugPrint('Error verifying initial camera: $error');
      }
    }
    await _installSpotsLayersIfNeeded();
  }

  Future<void> _onMapCreated(mapbox.MapboxMap mapboxMap) async {
    _mapboxMap = mapboxMap;
    widget.onMapReady?.call(mapboxMap);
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
    mapboxMap.gestures.updateSettings(
      mapbox.GesturesSettings(
        rotateEnabled: true,
        doubleTapToZoomInEnabled: true,
        doubleTouchToZoomOutEnabled: true,
        quickZoomEnabled: true,
        pitchEnabled: false,
        pinchPanEnabled: true,
      ),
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
        final rawUriToApply = activeFilter == SpotFilter.all
            ? updatedUri
            : await _spotsRepository.getGeoJsonUriForFilter(activeFilter);
        final uriToApply = await _resolveMapSourceUri(rawUriToApply);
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

    _styleLoadFallbackTimer?.cancel();
    _styleLoadFallbackTimer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted && _mapboxMap != null) {
        unawaited(_installSpotsLayersIfNeeded());
      }
    });
    unawaited(_spotsRepository.syncRemoteSpotsInBackground());
  }

  Future<void> _installSpotsLayersIfNeeded() async {
    while (_installingLayersFuture != null) {
      try {
        await _installingLayersFuture;
      } catch (_) {}
    }
    if (!mounted || _mapboxMap == null) return;
    final future = _doInstallSpotsLayers();
    _installingLayersFuture = future;
    try {
      await future;
    } finally {
      if (identical(_installingLayersFuture, future)) {
        _installingLayersFuture = null;
      }
    }
  }

  Future<void> _doInstallSpotsLayers() async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;

    try {
      if (await map.styleSourceExists(_spotsSourceId)) {
        if (mounted && _isLoading) {
          setState(() {
            _isLoading = false;
          });
        }
        return;
      }
    } catch (_) {
      // Style may still be initializing; continue cautiously.
    }

    if (mounted && !_isLoading) {
      setState(() {
        _isLoading = true;
      });
    }

    final initialFilter = _activeFilter;
    final rawInitialUri = await _spotsRepository.getGeoJsonUriForFilter(
      initialFilter,
    );
    final initialUri = await _resolveMapSourceUri(rawInitialUri);
    if (!mounted || _mapboxMap == null) return;

    try {
      if (await map.styleSourceExists(_spotsSourceId)) {
        if (mounted && _isLoading) {
          setState(() {
            _isLoading = false;
          });
        }
        return;
      }
    } catch (_) {}

    await map.addSource(
      mapbox.GeoJsonSource(
        id: _spotsSourceId,
        data: initialUri,
        cluster: true,
        clusterRadius: 54,
      ),
    );
    if (!mounted || _mapboxMap == null) return;

    await map.addLayer(
      mapbox.CircleLayer(
        id: _spotsClusterLayerId,
        sourceId: _spotsSourceId,
        filter: ['has', 'point_count'],
        circleColorExpression: [
          'step',
          ['get', 'point_count'],
          '#D3ECE6',
          100,
          '#9BD2CB',
          750,
          '#6FB3C8',
        ],
        circleRadiusExpression: [
          'step',
          ['get', 'point_count'],
          17.0,
          100,
          22.0,
          750,
          27.0,
        ],
        circleOpacity: 0.90,
        circleStrokeWidth: 2.0,
        circleStrokeColor: ParkingMapScreen.clusterHaloColor.toARGB32(),
        circleStrokeOpacity: 0.92,
      ),
    );
    if (!mounted || _mapboxMap == null) return;

    await map.addLayer(
      mapbox.SymbolLayer(
        id: _spotsCountLayerId,
        sourceId: _spotsSourceId,
        filter: ['has', 'point_count'],
        textFieldExpression: ['get', 'point_count_abbreviated'],
        textFont: ['DIN Offc Pro Medium', 'Arial Unicode MS Bold'],
        textSize: 12.5,
        textColor: ParkingMapScreen.clusterCountTextColor.toARGB32(),
      ),
    );
    if (!mounted || _mapboxMap == null) return;

    final selectedSiteId = _selectedSpot?.siteId;
    await map.addLayer(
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
          '#13795B',
          '#1E63B5',
        ],
        circleRadiusExpression: _singlesRadiusExpression(selectedSiteId),
        circleOpacity: 0.93,
        circleStrokeWidth: selectedSiteId == null ? 2.0 : null,
        circleStrokeWidthExpression: selectedSiteId == null
            ? null
            : (_singlesStrokeWidthProperty(selectedSiteId) as List<Object>),
        circleStrokeColor: Colors.white.toARGB32(),
        circleStrokeOpacity: 0.95,
      ),
    );
    if (!mounted || _mapboxMap == null) return;

    _registerMapInteractions(map);

    try {
      await map.addSource(
        mapbox.GeoJsonSource(
          id: _savedSpotsSourceId,
          data: _savedSpotsRepository.toGeoJsonString(),
        ),
      );
      await map.addLayer(
        mapbox.CircleLayer(
          id: _savedSpotsRingLayerId,
          sourceId: _savedSpotsSourceId,
          circleRadius: 13.5,
          circleOpacity: 0.0,
          circleStrokeWidth: 2.5,
          circleStrokeColor: _savedRingColor.toARGB32(),
          circleStrokeOpacity: 0.95,
        ),
      );
    } catch (error) {
      debugPrint('Error installing saved spots ring layer: $error');
    }

    try {
      await map.addSource(
        mapbox.GeoJsonSource(
          id: _destinationSourceId,
          data: _destinationGeoJson(),
        ),
      );
      await map.addLayer(
        mapbox.CircleLayer(
          id: _destinationPinLayerId,
          sourceId: _destinationSourceId,
          circleRadius: 9.5,
          circleColor: _destinationPinColor.toARGB32(),
          circleStrokeWidth: 3.0,
          circleStrokeColor: Colors.white.toARGB32(),
        ),
      );
    } catch (error) {
      debugPrint('Error installing destination pin layer: $error');
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });
  }

  void _registerMapInteractions(mapbox.MapboxMap map) {
    try {
      map.removeInteraction(_clusterTapInteractionId);
    } catch (_) {}
    try {
      map.removeInteraction(_singleSpotTapInteractionId);
    } catch (_) {}

    map.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: _spotsClusterLayerId),
        radius: defaultTargetPlatform == TargetPlatform.android ? 8.0 : 6.0,
        (feature, tapContext) async {
          final activeMap = _mapboxMap;
          if (!mounted || activeMap == null) return;
          await _handleClusterTap(activeMap, feature, tapContext);
        },
      ),
      interactionID: _clusterTapInteractionId,
    );

    // Register single-spot tap after clusters so unclustered spots take priority.
    map.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: _spotsSinglesLayerId),
        radius: defaultTargetPlatform == TargetPlatform.android ? 16.5 : 14.5,
        (feature, tapContext) {
          if (!mounted) return;
          final parkingSpot = ParkingSpot.fromJson(
            feature.properties,
            geometry: feature.geometry,
          );
          _selectSpot(parkingSpot);
        },
      ),
      interactionID: _singleSpotTapInteractionId,
    );
  }

  Future<void> _handleClusterTap(
    mapbox.MapboxMap map,
    mapbox.FeaturesetFeature feature,
    mapbox.MapContentGestureContext tapContext,
  ) async {
    try {
      final geometry = feature.geometry;
      final coordinates = geometry['coordinates'] as List?;
      final longitude =
          (coordinates != null && coordinates.isNotEmpty
              ? (coordinates.first as num?)?.toDouble()
              : null) ??
          tapContext.point.coordinates.lng.toDouble();
      final latitude =
          (coordinates != null && coordinates.length > 1
              ? (coordinates.last as num?)?.toDouble()
              : null) ??
          tapContext.point.coordinates.lat.toDouble();

      final cameraState = await map.getCameraState();
      if (!mounted || _mapboxMap == null) return;

      double? expansionZoom;
      try {
        final clusterFeature = <String?, Object?>{
          'type': 'Feature',
          'geometry': feature.geometry,
          'properties': feature.properties,
        };
        final result = await map.getGeoJsonClusterExpansionZoom(
          _spotsSourceId,
          clusterFeature,
        );
        final rawValue = result.value;
        final parsed = rawValue != null ? double.tryParse(rawValue) : null;
        if (parsed != null && parsed.isFinite) {
          expansionZoom = math.max(parsed, cameraState.zoom + 1.5);
        }
      } catch (error) {
        debugPrint('Cluster expansion zoom lookup failed: $error');
      }

      if (!mounted || _mapboxMap == null) return;
      final targetZoom = (expansionZoom ?? (cameraState.zoom + 2.5)).clamp(
        _minZoom,
        _maxZoom,
      );

      await map.easeTo(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position(longitude, latitude),
          ),
          zoom: targetZoom,
        ),
        mapbox.MapAnimationOptions(duration: 320),
      );
    } catch (error) {
      debugPrint('Error zooming into cluster: $error');
    }
  }

  Future<void> _onMapIdle(mapbox.MapIdleEventData eventData) async {
    debugPrint('Map Idle');
  }

  @override
  Widget build(BuildContext context) {
    _schedulePostFrameSyncs();
    final isDark = MapOverlayStyle.isDark(context);
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final safePadding = MediaQuery.paddingOf(context);
    final screenSize = MediaQuery.sizeOf(context);
    final compactHeader = screenSize.height < 520;
    final compactLandscape =
        compactHeader &&
        screenSize.width > screenSize.height &&
        screenSize.width >= 420;
    final compactPortraitSheetOpen =
        _selectedSpot != null && !compactLandscape && compactHeader;

    final mapWidget =
        widget.mapWidgetBuilder?.call(context) ??
        mapbox.MapWidget(
          key: const ValueKey('mapboxMap'),
          styleUri: _initialStyleUri ?? mapbox.MapboxStyles.MAPBOX_STREETS,
          textureView: widget.androidTextureView ? true : null,
          viewport: mapbox.CameraViewportState(
            center: mapbox.Point(coordinates: _nycCenter),
            zoom: 12.0,
          ),
          onMapCreated: _onMapCreated,
          onStyleLoadedListener: _onStyleLoaded,
          onMapIdleListener: _onMapIdle,
          onMapLoadErrorListener: (event) =>
              debugPrint('Mapbox load error: ${event.type} - ${event.message}'),
        );

    final baseBottom = math.max(24.0, safePadding.bottom + 12.0);
    final estimatedControlStackHeight = isIOS ? 152.0 : 160.0;
    final filterReserve = math.max(
      safePadding.top + 88.0,
      _topOverlayHeight > 0 ? _topOverlayHeight + 8.0 : 0.0,
    );
    final maxBottom = math.max(
      baseBottom,
      screenSize.height - filterReserve - estimatedControlStackHeight,
    );
    final sheetReserve = (_selectedSpot != null && !compactLandscape)
        ? _detailsSheetHeight + 10.0
        : 0.0;
    final rightControlsBottom = math
        .max(baseBottom, sheetReserve)
        .clamp(baseBottom, maxBottom);
    final compactSheetMaxHeight = (compactLandscape || compactPortraitSheetOpen)
        ? math.max(120.0, screenSize.height - filterReserve - 12.0)
        : null;

    return PopScope(
      canPop: _selectedSpot == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _selectedSpot != null) {
          _dismissSelectedSpot();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: Stack(
          children: [
            ExcludeSemantics(
              excluding: _isLoading,
              child: CallbackShortcuts(
                bindings: <ShortcutActivator, VoidCallback>{
                  if (!_isLoading && _selectedSpot != null)
                    const SingleActivator(LogicalKeyboardKey.escape):
                        _dismissSelectedSpot,
                },
                child: FocusScope(
                  node: _mapFocusScopeNode,
                  autofocus: true,
                  canRequestFocus: !_isLoading,
                  child: FocusTraversalGroup(
                    policy: OrderedTraversalPolicy(),
                    child: Scaffold(
                      body: Stack(
                        children: [
                          Semantics(
                            sortKey: const OrdinalSortKey(2.0),
                            container: true,
                            explicitChildNodes: true,
                            label: 'Interactive NYC bicycle parking map',
                            child: FocusTraversalOrder(
                              order: const NumericFocusOrder(2.0),
                              child: mapWidget,
                            ),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: safePadding.top + 68.0,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: <Color>[
                                      isDark
                                          ? const Color(0x990F172A)
                                          : const Color(0xB8F8FAFC),
                                      isDark
                                          ? const Color(0x000F172A)
                                          : const Color(0x00F8FAFC),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: KeyedSubtree(
                              key: _topOverlayKey,
                              child: SafeArea(
                                bottom: false,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    KeyedSubtree(
                                      key: _headerOverlayKey,
                                      child: compactHeader
                                          ? SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 6,
                                                  ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Semantics(
                                                    sortKey:
                                                        const OrdinalSortKey(
                                                          0.5,
                                                        ),
                                                    container: true,
                                                    explicitChildNodes: true,
                                                    child: FocusTraversalOrder(
                                                      order:
                                                          const NumericFocusOrder(
                                                            0.5,
                                                          ),
                                                      child: MapSearchBar(
                                                        compact: true,
                                                        activeDestinationTitle:
                                                            _activeDestination
                                                                ?.title,
                                                        onTapSearch:
                                                            _openDestinationSearch,
                                                        onClearDestination:
                                                            _clearDestination,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Semantics(
                                                    sortKey:
                                                        const OrdinalSortKey(
                                                          0.75,
                                                        ),
                                                    container: true,
                                                    explicitChildNodes: true,
                                                    child: FocusTraversalOrder(
                                                      order:
                                                          const NumericFocusOrder(
                                                            0.75,
                                                          ),
                                                      child:
                                                          SavedSpotsPillButton(
                                                            count:
                                                                _savedSpotsRepository
                                                                    .count,
                                                            onPressed:
                                                                _openSavedSpots,
                                                          ),
                                                    ),
                                                  ),
                                                  Semantics(
                                                    sortKey:
                                                        const OrdinalSortKey(
                                                          1.0,
                                                        ),
                                                    container: true,
                                                    explicitChildNodes: true,
                                                    child: FocusTraversalOrder(
                                                      order:
                                                          const NumericFocusOrder(
                                                            1.0,
                                                          ),
                                                      child: SpotFilterBar(
                                                        selectedFilter:
                                                            _activeFilter,
                                                        onFilterSelected:
                                                            _onFilterSelected,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )
                                          : Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                        12,
                                                        8,
                                                        12,
                                                        0,
                                                      ),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: Semantics(
                                                          sortKey:
                                                              const OrdinalSortKey(
                                                                0.5,
                                                              ),
                                                          container: true,
                                                          explicitChildNodes:
                                                              true,
                                                          child: FocusTraversalOrder(
                                                            order:
                                                                const NumericFocusOrder(
                                                                  0.5,
                                                                ),
                                                            child: MapSearchBar(
                                                              activeDestinationTitle:
                                                                  _activeDestination
                                                                      ?.title,
                                                              onTapSearch:
                                                                  _openDestinationSearch,
                                                              onClearDestination:
                                                                  _clearDestination,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Semantics(
                                                        sortKey:
                                                            const OrdinalSortKey(
                                                              0.75,
                                                            ),
                                                        container: true,
                                                        explicitChildNodes:
                                                            true,
                                                        child: FocusTraversalOrder(
                                                          order:
                                                              const NumericFocusOrder(
                                                                0.75,
                                                              ),
                                                          child:
                                                              SavedSpotsPillButton(
                                                                count:
                                                                    _savedSpotsRepository
                                                                        .count,
                                                                onPressed:
                                                                    _openSavedSpots,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Semantics(
                                                  sortKey: const OrdinalSortKey(
                                                    1.0,
                                                  ),
                                                  container: true,
                                                  explicitChildNodes: true,
                                                  child: FocusTraversalOrder(
                                                    order:
                                                        const NumericFocusOrder(
                                                          1.0,
                                                        ),
                                                    child: SpotFilterBar(
                                                      selectedFilter:
                                                          _activeFilter,
                                                      onFilterSelected:
                                                          _onFilterSelected,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                    ),
                                    if (_statusMessage != null) ...[
                                      const SizedBox(height: 6),
                                      Padding(
                                        padding: EdgeInsets.only(
                                          right: compactLandscape
                                              ? (isIOS ? 68.0 : 72.0)
                                              : 0,
                                        ),
                                        child: Semantics(
                                          sortKey: const OrdinalSortKey(1.5),
                                          container: true,
                                          explicitChildNodes: true,
                                          child: FocusTraversalOrder(
                                            order: const NumericFocusOrder(1.5),
                                            child: MapStatusBanner(
                                              message: _statusMessage!,
                                              onDismiss: _dismissStatusMessage,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                            ),
                            ),
                          ),
                          if (!compactPortraitSheetOpen)
                            Positioned(
                              right: 14.0 + safePadding.right,
                              bottom: rightControlsBottom,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Semantics(
                                    sortKey: const OrdinalSortKey(3.0),
                                    container: true,
                                    explicitChildNodes: true,
                                    child: FocusTraversalOrder(
                                      order: const NumericFocusOrder(3.0),
                                      child: MapZoomControls(
                                        onZoomIn: () => _zoomBy(1.0),
                                        onZoomOut: () => _zoomBy(-1.0),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  AdaptiveFab(
                                    inline: true,
                                    onPressed: _centerOnUser,
                                    sortKey: const OrdinalSortKey(4.0),
                                    focusOrder: const NumericFocusOrder(4.0),
                                  ),
                                ],
                              ),
                            ),
                          if (_selectedSpot != null)
                            Positioned(
                              left: 0,
                              right: compactLandscape
                                  ? (isIOS ? 68.0 : 72.0) + safePadding.right
                                  : 0,
                              bottom: 0,
                              child: Semantics(
                                sortKey: const OrdinalSortKey(5.0),
                                container: true,
                                explicitChildNodes: true,
                                child: FocusTraversalOrder(
                                  order: const NumericFocusOrder(5.0),
                                  child: MediaQuery.removePadding(
                                    context: context,
                                    removeRight: compactLandscape,
                                    child: KeyedSubtree(
                                      key: _detailsSheetKey,
                                      child: SpotDetailsSheet(
                                        parkingSpot: _selectedSpot!,
                                        maxHeight: compactSheetMaxHeight,
                                        isSaved: _savedSpotsRepository.isSaved(
                                          _selectedSpot!.siteId,
                                        ),
                                        onToggleSaved: () => unawaited(
                                          _toggleSavedSpot(_selectedSpot!),
                                        ),
                                        onStreetViewPressed: () =>
                                            StreetViewLauncher.launchStreetView(
                                              context,
                                              spot: _selectedSpot!,
                                              analytics: _analyticsService,
                                              onErrorMessage:
                                                  _showStatusMessage,
                                            ),
                                        onNavigatePressed: () =>
                                            SpotDirectionsLauncher
                                                .launchDirections(
                                                  context,
                                                  spot: _selectedSpot!,
                                                  analytics: _analyticsService,
                                                  onErrorMessage:
                                                      _showStatusMessage,
                                                ),
                                        onClose: _dismissSelectedSpot,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _buildLoadingIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingIndicator() {
    return Visibility(visible: _isLoading, child: _buildLoading());
  }

  Widget _buildLoading() {
    return Stack(
      children: [
        ModalBarrier(
          color: Colors.black.withValues(alpha: 0.45),
          dismissible: false,
        ),
        Center(
          child: Semantics(
            container: true,
            liveRegion: true,
            label: 'Loading bicycle parking spots',
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(14),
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
