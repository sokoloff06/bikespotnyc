import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/local_geojson_server.dart';
import 'package:bikespotnyc/core/data/secure_spots_repository.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:bikespotnyc/features/att/att_prompt_service.dart';
import 'package:bikespotnyc/features/crowd_reports/crowd_report_service.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:bikespotnyc/features/crowd_reports/nyc_311_tickets_repository.dart';
import 'package:bikespotnyc/features/crowd_reports/widgets/nyc_dot_report_sheet.dart';
import 'package:bikespotnyc/features/crowd_reports/widgets/spot_community_status_section.dart';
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
import 'package:bikespotnyc/features/secure_parking/secure_booking_launcher.dart';
import 'package:bikespotnyc/features/secure_parking/widgets/secure_spot_details_sheet.dart';
import 'package:bikespotnyc/features/secure_parking/widgets/secure_tier_filter_bar.dart';
import 'package:bikespotnyc/features/spot_details/spot_directions_launcher.dart';
import 'package:bikespotnyc/features/spot_details/street_view_launcher.dart';
import 'package:bikespotnyc/features/spot_details/widgets/spot_details_sheet.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' hide Element;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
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

  /// High-contrast violet fill for enclosed secure bike pod pins.
  static const Color securePodColor = MapOverlayStyle.securePodColor;

  /// High-contrast violet fill for covered DOT shelter pins.
  static const Color secureShelterColor = MapOverlayStyle.secureShelterColor;

  /// Deep violet fill for staffed Local Law 51 garage pins.
  static const Color secureGarageColor = MapOverlayStyle.secureGarageColor;

  /// Soft lavender cluster fill (`< 5` sheltered spots).
  static const Color secureClusterSmallColor =
      MapOverlayStyle.secureClusterSmallColor;

  /// Medium lavender cluster fill (`5 - 14` sheltered spots).
  static const Color secureClusterMediumColor =
      MapOverlayStyle.secureClusterMediumColor;

  /// Large violet-mist cluster fill (`15+` sheltered spots).
  static const Color secureClusterLargeColor =
      MapOverlayStyle.secureClusterLargeColor;

  /// Deep indigo ink applied to sheltered cluster count labels (`>= 9.4:1`).
  static const Color secureClusterCountTextColor =
      MapOverlayStyle.secureClusterCountTextColor;

  /// Soft peach cluster fill (`< 20` garages).
  static const Color garageClusterSmallColor =
      MapOverlayStyle.garageClusterSmallColor;

  /// Medium peach cluster fill (`20 - 99` garages).
  static const Color garageClusterMediumColor =
      MapOverlayStyle.garageClusterMediumColor;

  /// Large copper-tint cluster fill (`100+` garages).
  static const Color garageClusterLargeColor =
      MapOverlayStyle.garageClusterLargeColor;

  /// Deep espresso ink applied to garage cluster count labels (`>= 9.7:1`).
  static const Color garageClusterCountTextColor =
      MapOverlayStyle.garageClusterCountTextColor;

  /// Soft emerald-mint cluster fill (`< 20` Bike Corrals).
  static const Color corralClusterSmallColor =
      MapOverlayStyle.corralClusterSmallColor;

  /// Medium emerald-mint cluster fill (`20 - 99` Bike Corrals).
  static const Color corralClusterMediumColor =
      MapOverlayStyle.corralClusterMediumColor;

  /// Large emerald cluster fill (`100+` Bike Corrals).
  static const Color corralClusterLargeColor =
      MapOverlayStyle.corralClusterLargeColor;

  /// Deep forest ink applied to Bike Corral cluster count labels (`>= 6.3:1`).
  static const Color corralClusterCountTextColor =
      MapOverlayStyle.corralClusterCountTextColor;

  /// Soft sky-blue cluster fill (`< 100` Sidewalk Racks).
  static const Color rackClusterSmallColor =
      MapOverlayStyle.rackClusterSmallColor;

  /// Medium sky-blue cluster fill (`100 - 749` Sidewalk Racks).
  static const Color rackClusterMediumColor =
      MapOverlayStyle.rackClusterMediumColor;

  /// Large cornflower-blue cluster fill (`750+` Sidewalk Racks).
  static const Color rackClusterLargeColor =
      MapOverlayStyle.rackClusterLargeColor;

  /// Deep slate ink applied to Sidewalk Rack cluster count labels (`>= 9.8:1`).
  static const Color rackClusterCountTextColor =
      MapOverlayStyle.rackClusterCountTextColor;

  /// Resolves the Mapbox style URI for the given platform [brightness].
  static String styleUriForBrightness(Brightness brightness) {
    return brightness == Brightness.dark
        ? mapbox.MapboxStyles.DARK
        : mapbox.MapboxStyles.MAPBOX_STREETS;
  }

  /// Optional repository override for dependency injection and testing.
  final SpotsRepository? spotsRepository;

  /// Optional secure spots repository override for dependency injection and testing.
  final SecureSpotsRepository? secureSpotsRepository;

  /// Optional analytics override for dependency injection and testing.
  final AnalyticsService? analyticsService;

  /// Optional ATT timing service override for dependency injection and testing.
  final AttPromptService? attPromptService;

  /// Optional saved spots repository override for dependency injection and testing.
  final SavedSpotsRepository? savedSpotsRepository;

  /// Optional destination search service override for dependency injection and testing.
  final DestinationSearchService? destinationSearchService;

  /// Optional crowd report service override for dependency injection and testing.
  final CrowdReportService? crowdReportService;

  /// Optional NYC 311 tickets repository override for dependency injection and testing.
  final Nyc311TicketsRepository? nyc311TicketsRepository;

  /// Optional map widget builder override for headless widget testing.
  final WidgetBuilder? mapWidgetBuilder;

  /// Initial loading overlay state (overridable for widget testing).
  final bool initialLoading;

  /// Initial non-blocking filter loading pill state (for widget testing).
  @visibleForTesting
  final bool initialFilterLoading;

  /// Whether to skip native platform SDK/location setup (for widget tests).
  final bool skipPlatformInit;

  /// Optional pre-selected spot for widget testing.
  @visibleForTesting
  final ParkingSpot? initialSelectedSpot;

  /// Optional pre-selected secure parking spot for widget testing.
  @visibleForTesting
  final SecureSpot? initialSelectedSecureSpot;

  /// Optional initial active filter for widget testing.
  @visibleForTesting
  final SpotFilter initialFilter;

  /// Optional hook exposing the spot-selection callback for widget testing.
  @visibleForTesting
  final void Function(ValueSetter<ParkingSpot> selectSpot)? onSpotSelectorReady;

  /// Optional hook exposing the secure-spot selection callback for widget testing.
  @visibleForTesting
  final void Function(ValueSetter<SecureSpot> selectSecureSpot)?
  onSecureSpotSelectorReady;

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
    this.secureSpotsRepository,
    this.analyticsService,
    this.attPromptService,
    this.savedSpotsRepository,
    this.destinationSearchService,
    this.crowdReportService,
    this.nyc311TicketsRepository,
    this.mapWidgetBuilder,
    this.initialLoading = true,
    this.initialFilterLoading = false,
    this.skipPlatformInit = false,
    this.initialSelectedSpot,
    this.initialSelectedSecureSpot,
    this.initialFilter = SpotFilter.all,
    this.onSpotSelectorReady,
    this.onSecureSpotSelectorReady,
    this.onMapReady,
    this.androidTextureView = false,
  });

  @override
  State<ParkingMapScreen> createState() => _ParkingMapScreenState();
}

class _ParkingMapScreenState extends State<ParkingMapScreen>
    with WidgetsBindingObserver {
  static const String _spotsSourceId = 'spots';
  static const String _spotsClusterLayerId = 'spots-cluster';
  static const String _spotsCountLayerId = 'spots-count';
  static const String _spotsSinglesLayerId = 'spots-singles';
  static const String _secureSpotsSourceId = 'secure-spots';
  static const String _secureSpotsClusterLayerId = 'secure-spots-cluster';
  static const String _secureSpotsCountLayerId = 'secure-spots-count';
  static const String _secureSpotsSinglesLayerId = 'secure-spots-singles';
  static const String _savedSpotsSourceId = 'saved-spots';
  static const String _savedSpotsRingLayerId = 'saved-spots-ring';
  static const String _destinationSourceId = 'destination-pin';
  static const String _destinationPinLayerId = 'destination-pin-layer';
  static const String _clusterTapInteractionId = 'spots-cluster-tap';
  static const String _singleSpotTapInteractionId = 'single-spot-tap';
  static const String _secureClusterTapInteractionId =
      'secure-spots-cluster-tap';
  static const String _secureSingleTapInteractionId = 'secure-single-spot-tap';
  static const double _minZoom = 0.0;
  static const double _maxZoom = 22.0;
  static const Duration _resumeSyncInterval = Duration(hours: 6);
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
  late final SecureSpotsRepository _secureSpotsRepository;
  late final bool _ownsSecureSpotsRepository;
  late final AnalyticsService _analyticsService;
  AttPromptService? _attPromptService;
  late final SavedSpotsRepository _savedSpotsRepository;
  late final bool _ownsSavedSpotsRepository;
  late final DestinationSearchService _destinationSearchService;
  CrowdReportService? _crowdReportService;
  Nyc311TicketsRepository? _nyc311TicketsRepository;
  IncomingDestinationBridge? _incomingDestinationBridge;

  mapbox.MapboxMap? _mapboxMap;
  Position? _currentPosition;
  String? _locationUnavailableMessage;
  String? _statusMessage;
  Timer? _statusBannerTimer;
  SpotFilter _activeFilter = SpotFilter.all;
  SecurityTier? _activeSecureTier;
  ParkingSpot? _selectedSpot;
  SecureSpot? _selectedSecureSpot;
  SpotCommunityState? _selectedSpotCommunityState;
  List<Nyc311Ticket> _selectedSpotTickets = const <Nyc311Ticket>[];
  bool _isSubmittingCommunityReport = false;
  String? _communityFeedbackMessage;
  DestinationResult? _activeDestination;
  double _detailsSheetHeight = 0.0;
  double _topOverlayHeight = 0.0;
  int _filterRequestToken = 0;
  int _secureFilterRequestToken = 0;
  double? _lastCompassMarginTop;
  String? _initialStyleUri;
  String? _activeStyleUri;
  Future<void>? _installingLayersFuture;
  bool _initialCameraVerified = false;
  Timer? _styleLoadFallbackTimer;
  Timer? _renderFallbackTimer;
  late bool _isLoading;
  late bool _isFilteringSpots;
  String _filterLoadingLabel = 'Updating spots…';
  bool _sourceUpdatesInFlight = false;
  final Set<String> _pendingSourceIds = <String>{};
  String? _lastAppliedSpotsUri;
  String? _lastAppliedSecureUri;
  DateTime? _lastSyncCheckAt;
  StreamSubscription<Position>? _positionStreamSubscription;
  StreamSubscription<String>? _spotsUpdatedSubscription;
  StreamSubscription<String>? _secureSpotsUpdatedSubscription;

  bool get _hasSelectedSheet =>
      _selectedSpot != null || _selectedSecureSpot != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isLoading = widget.initialLoading;
    _isFilteringSpots = widget.initialFilterLoading;
    _activeFilter = widget.initialFilter;
    _selectedSpot = widget.initialSelectedSpot;
    _selectedSecureSpot = widget.initialSelectedSecureSpot;
    _spotsRepository =
        widget.spotsRepository ?? context.read<SpotsRepository>();
    final (secureRepo, ownsSecureRepo) = _resolveSecureSpotsRepository();
    _secureSpotsRepository = secureRepo;
    _ownsSecureSpotsRepository = ownsSecureRepo;
    _analyticsService =
        widget.analyticsService ?? context.read<AnalyticsService>();
    _attPromptService = _resolveAttPromptService();
    final (savedRepo, ownsSavedRepo) = _resolveSavedSpotsRepository();
    _savedSpotsRepository = savedRepo;
    _ownsSavedSpotsRepository = ownsSavedRepo;
    _savedSpotsRepository.addListener(_onSavedSpotsChanged);
    unawaited(_savedSpotsRepository.load());
    _destinationSearchService = _resolveDestinationSearchService();
    _crowdReportService = _resolveCrowdReportService();
    _nyc311TicketsRepository = _resolveNyc311TicketsRepository();
    if (_nyc311TicketsRepository != null && !widget.skipPlatformInit) {
      unawaited(_nyc311TicketsRepository!.loadCachedTickets());
    }
    widget.onSpotSelectorReady?.call(_selectSpot);
    widget.onSecureSpotSelectorReady?.call(_selectSecureSpot);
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

  (SecureSpotsRepository, bool) _resolveSecureSpotsRepository() {
    if (widget.secureSpotsRepository != null) {
      return (widget.secureSpotsRepository!, false);
    }
    try {
      return (context.read<SecureSpotsRepository>(), false);
    } on ProviderNotFoundException {
      return (SecureSpotsRepository(), true);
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

  CrowdReportService? _resolveCrowdReportService() {
    if (widget.crowdReportService != null) {
      return widget.crowdReportService;
    }
    try {
      return context.read<CrowdReportService>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  Nyc311TicketsRepository? _resolveNyc311TicketsRepository() {
    if (widget.nyc311TicketsRepository != null) {
      return widget.nyc311TicketsRepository;
    }
    try {
      return context.read<Nyc311TicketsRepository>();
    } on ProviderNotFoundException {
      return null;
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
    WidgetsBinding.instance.removeObserver(this);
    _styleLoadFallbackTimer?.cancel();
    _styleLoadFallbackTimer = null;
    _renderFallbackTimer?.cancel();
    _renderFallbackTimer = null;
    _statusBannerTimer?.cancel();
    _statusBannerTimer = null;
    _spotsUpdatedSubscription?.cancel();
    _secureSpotsUpdatedSubscription?.cancel();
    _positionStreamSubscription?.cancel();
    _incomingDestinationBridge?.dispose();
    _savedSpotsRepository.removeListener(_onSavedSpotsChanged);
    if (_ownsSavedSpotsRepository) {
      _savedSpotsRepository.dispose();
    }
    if (_ownsSecureSpotsRepository) {
      _secureSpotsRepository.dispose();
    }
    _mapFocusScopeNode.dispose();
    unawaited(_localGeoJsonServer.dispose());
    _mapboxMap?.dispose();
    _mapboxMap = null;
    _lastCompassMarginTop = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed ||
        widget.skipPlatformInit ||
        _mapboxMap == null) {
      return;
    }
    final lastCheck = _lastSyncCheckAt;
    if (lastCheck == null ||
        DateTime.now().difference(lastCheck) >= _resumeSyncInterval) {
      _lastSyncCheckAt = DateTime.now();
      unawaited(_spotsRepository.syncRemoteSpotsInBackground());
      unawaited(_secureSpotsRepository.syncRemoteSpotsInBackground());
      if (_nyc311TicketsRepository != null) {
        unawaited(_nyc311TicketsRepository!.syncInBackground());
      }
    }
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
    final cachedState = _crowdReportService?.peekCachedState(spot.siteId);
    final nearbyTickets =
        _nyc311TicketsRepository?.findNearbyTickets(
          spot.latitude,
          spot.longitude,
        ) ??
        const <Nyc311Ticket>[];
    setState(() {
      _selectedSecureSpot = null;
      _selectedSpot = spot;
      _selectedSpotCommunityState =
          cachedState ?? SpotCommunityState.empty(spot.siteId);
      _selectedSpotTickets = nearbyTickets;
      _isSubmittingCommunityReport = false;
      _communityFeedbackMessage = null;
    });
    unawaited(_updateSelectedSpotHighlight(spot.siteId));
    unawaited(_updateSelectedSecureSpotHighlight(null));
    final crowdService = _crowdReportService;
    if (crowdService != null) {
      unawaited(_loadCommunityStateForSpot(spot.siteId, crowdService));
    }
  }

  Future<void> _loadCommunityStateForSpot(
    String siteId,
    CrowdReportService service,
  ) async {
    final state = await service.fetchSpotState(siteId);
    if (!mounted || _selectedSpot?.siteId != siteId) return;
    setState(() {
      _selectedSpotCommunityState = state;
    });
  }

  Future<void> _submitCommunityVote(
    ParkingSpot spot,
    SpotReportStatus status, {
    Uint8List? jpegBytes,
  }) async {
    final service = _crowdReportService;
    if (service == null || _isSubmittingCommunityReport) return;
    setState(() {
      _isSubmittingCommunityReport = true;
      _communityFeedbackMessage = null;
    });
    try {
      final updated = await service.submitReport(
        spot: spot,
        status: status,
        jpegBytes: jpegBytes,
      );
      if (!mounted || _selectedSpot?.siteId != spot.siteId) return;
      setState(() {
        _selectedSpotCommunityState = updated;
        _isSubmittingCommunityReport = false;
        _communityFeedbackMessage = jpegBytes != null
            ? 'Report & photo saved. Thanks for helping NYC cyclists!'
            : 'Saved: ${status.label}. Thanks for checking in!';
      });
    } catch (error) {
      if (!mounted || _selectedSpot?.siteId != spot.siteId) return;
      setState(() {
        _isSubmittingCommunityReport = false;
        _communityFeedbackMessage =
            'Could not submit report right now. Check your connection and try again.';
      });
      debugPrint('Failed to submit crowd report: $error');
    }
  }

  Future<void> _pickAndUploadRackPhoto(ParkingSpot spot) async {
    final service = _crowdReportService;
    if (service == null || _isSubmittingCommunityReport) return;
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final ImageSource? source;
    if (isIOS) {
      source = await showCupertinoModalPopup<ImageSource>(
        context: context,
        builder: (popupContext) => CupertinoActionSheet(
          title: const Text('Add Rack Photo'),
          message: const Text('Attach a photo of this bike rack (max 2 MB).'),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () =>
                  Navigator.of(popupContext).pop(ImageSource.camera),
              child: const Text('Take Photo'),
            ),
            CupertinoActionSheetAction(
              onPressed: () =>
                  Navigator.of(popupContext).pop(ImageSource.gallery),
              child: const Text('Choose from Library'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(popupContext).pop(),
            child: const Text('Cancel'),
          ),
        ),
      );
    } else {
      source = await showModalBottomSheet<ImageSource>(
        context: context,
        useSafeArea: true,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'Add Rack Photo',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                minTileHeight: 48,
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take Photo'),
                onTap: () =>
                    Navigator.of(sheetContext).pop(ImageSource.camera),
              ),
              ListTile(
                minTileHeight: 48,
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from Library'),
                onTap: () =>
                    Navigator.of(sheetContext).pop(ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
    }
    if (source == null || !mounted) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > CrowdReportService.maxPhotoBytes) {
        if (!mounted) return;
        setState(() {
          _communityFeedbackMessage =
              'Photo exceeds the 2 MB limit. Try taking another photo.';
        });
        return;
      }
      final currentStatus =
          _selectedSpotCommunityState?.userVote?.status ??
          SpotReportStatus.stillThere;
      await _submitCommunityVote(spot, currentStatus, jpegBytes: bytes);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _communityFeedbackMessage =
            'Unable to access camera or photos. Check app permissions.';
      });
      debugPrint('Rack photo picker error: $error');
    }
  }

  Future<void> _flagCommunityPhoto(
    ParkingSpot spot,
    PhotoFlagReason reason,
  ) async {
    final service = _crowdReportService;
    final photoUid = _selectedSpotCommunityState?.summary.latestPhotoUid;
    if (service == null || photoUid == null || photoUid.isEmpty) return;
    setState(() {
      _isSubmittingCommunityReport = true;
    });
    try {
      final updated = await service.flagPhoto(
        siteId: spot.siteId,
        photoUid: photoUid,
        reason: reason,
      );
      if (!mounted || _selectedSpot?.siteId != spot.siteId) return;
      setState(() {
        _selectedSpotCommunityState = updated;
        _isSubmittingCommunityReport = false;
        _communityFeedbackMessage =
            'Photo flagged and removed for review. Thank you.';
      });
    } catch (error) {
      if (!mounted || _selectedSpot?.siteId != spot.siteId) return;
      setState(() {
        _isSubmittingCommunityReport = false;
        _communityFeedbackMessage =
            'Could not flag photo right now. Please try again.';
      });
      debugPrint('Failed to flag community photo: $error');
    }
  }

  void _openNycDotReportSheet(ParkingSpot spot) {
    final issueStatus = _selectedSpotCommunityState?.userVote?.status.isIssue ==
            true
        ? _selectedSpotCommunityState?.userVote?.status
        : null;
    unawaited(
      showNycDotReportSheet(
        context,
        spot: spot,
        analytics: _analyticsService,
        issueStatus: issueStatus,
        onStatusMessage: _showStatusMessage,
      ),
    );
  }

  void _selectSecureSpot(SecureSpot spot) {
    unawaited(_analyticsService.logParkingDetailsViewed(spot.toParkingSpot()));
    unawaited(_attPromptService?.onSpotSelected());
    if (!mounted) return;
    setState(() {
      _selectedSpot = null;
      _selectedSecureSpot = spot;
    });
    unawaited(_updateSelectedSpotHighlight(null));
    unawaited(_updateSelectedSecureSpotHighlight(spot.secureId));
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
      _selectedSecureSpot = null;
      _detailsSheetHeight = 0.0;
    });
    unawaited(_updateSelectedSpotHighlight(null));
    unawaited(_updateSelectedSecureSpotHighlight(null));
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
          unawaited(_openSavedSpotFromSheet(spot));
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

  Future<void> _openSavedSpotFromSheet(ParkingSpot spot) async {
    SecureSpot? secureMatch;
    try {
      secureMatch = await _secureSpotsRepository.findById(spot.siteId);
    } catch (_) {
      secureMatch = null;
    }
    if (!mounted) return;
    if (secureMatch != null) {
      if (secureMatch.securityTier == SecurityTier.staffedGarage) {
        if (_activeFilter != SpotFilter.garagesOnly) {
          await _onFilterSelected(SpotFilter.garagesOnly);
        }
      } else if (_activeFilter != SpotFilter.all &&
          _activeFilter != SpotFilter.shelteredOnly) {
        await _onFilterSelected(SpotFilter.shelteredOnly);
      } else if (_activeFilter == SpotFilter.shelteredOnly &&
          _activeSecureTier != null &&
          _activeSecureTier != secureMatch.securityTier) {
        await _onSecureTierSelected(null);
      }
      _selectSecureSpot(secureMatch);
    } else {
      if (_activeFilter.isSecureOnlyOverlay) {
        await _onFilterSelected(SpotFilter.all);
      }
      _selectSpot(spot);
    }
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
    if (!_hasSelectedSheet || !mounted) return;
    setState(() {
      _selectedSpot = null;
      _selectedSecureSpot = null;
      _detailsSheetHeight = 0.0;
    });
    unawaited(_updateSelectedSpotHighlight(null));
    unawaited(_updateSelectedSecureSpotHighlight(null));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mapFocusScopeNode.canRequestFocus) {
        _mapFocusScopeNode.requestFocus();
      }
    });
  }

  Future<void> _updateSelectedSecureSpotHighlight(
    String? selectedSecureId,
  ) async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    try {
      final exists = await map.styleLayerExists(_secureSpotsSinglesLayerId);
      if (!mounted || !exists || _mapboxMap == null) return;
      await map.setStyleLayerProperty(
        _secureSpotsSinglesLayerId,
        'circle-radius',
        _secureSinglesRadiusExpression(selectedSecureId),
      );
      await map.setStyleLayerProperty(
        _secureSpotsSinglesLayerId,
        'circle-stroke-width',
        _secureSinglesStrokeWidthProperty(selectedSecureId),
      );
    } catch (error) {
      debugPrint('Error highlighting selected secure spot: $error');
    }
  }

  List<Object> _secureSinglesRadiusExpression(String? selectedSecureId) {
    final baseExpression = <Object>[
      'match',
      <Object>['get', 'security_tier'],
      'enclosed_pod',
      11.0,
      'covered_shelter',
      9.5,
      8.5,
    ];
    if (selectedSecureId == null || selectedSecureId.isEmpty) {
      return baseExpression;
    }
    return <Object>[
      'case',
      <Object>[
        '==',
        <Object>['get', 'secure_id'],
        selectedSecureId,
      ],
      14.0,
      baseExpression,
    ];
  }

  Object _secureSinglesStrokeWidthProperty(String? selectedSecureId) {
    if (selectedSecureId == null || selectedSecureId.isEmpty) {
      return 2.25;
    }
    return <Object>[
      'case',
      <Object>[
        '==',
        <Object>['get', 'secure_id'],
        selectedSecureId,
      ],
      3.5,
      2.25,
    ];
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
    if (!_hasSelectedSheet) {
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

  List<Object> _regularClusterColorExpression(SpotFilter filter) {
    switch (filter) {
      case SpotFilter.corralsOnly:
        return <Object>[
          'step',
          <Object>['get', 'point_count'],
          '#D1FAE5',
          20,
          '#A7F3D0',
          100,
          '#6EE7B7',
        ];
      case SpotFilter.sidewalkRacksOnly:
        return <Object>[
          'step',
          <Object>['get', 'point_count'],
          '#DBEAFE',
          100,
          '#BFDBFE',
          750,
          '#93C5FD',
        ];
      case SpotFilter.all:
      case SpotFilter.shelteredOnly:
      case SpotFilter.garagesOnly:
        return <Object>[
          'step',
          <Object>['get', 'point_count'],
          '#E2E8F0',
          100,
          '#CBD5E1',
          750,
          '#94A3B8',
        ];
    }
  }

  Color _regularClusterTextColor(SpotFilter filter) {
    switch (filter) {
      case SpotFilter.corralsOnly:
        return ParkingMapScreen.corralClusterCountTextColor;
      case SpotFilter.sidewalkRacksOnly:
        return ParkingMapScreen.rackClusterCountTextColor;
      case SpotFilter.all:
      case SpotFilter.shelteredOnly:
      case SpotFilter.garagesOnly:
        return ParkingMapScreen.clusterCountTextColor;
    }
  }

  List<Object> _secureClusterColorExpression(SpotFilter filter) {
    if (filter == SpotFilter.garagesOnly) {
      return <Object>[
        'step',
        <Object>['get', 'point_count'],
        '#FFEDD5',
        20,
        '#FED7AA',
        100,
        '#FDBA74',
      ];
    }
    return <Object>[
      'step',
      <Object>['get', 'point_count'],
      '#EDE9FE',
      5,
      '#DDD6FE',
      15,
      '#C4B5FD',
    ];
  }

  Color _secureClusterTextColor(SpotFilter filter) {
    if (filter == SpotFilter.garagesOnly) {
      return ParkingMapScreen.garageClusterCountTextColor;
    }
    return ParkingMapScreen.secureClusterCountTextColor;
  }

  Color _filterAccentColor(SpotFilter filter, {required bool isDark}) {
    switch (filter) {
      case SpotFilter.all:
        return isDark
            ? MapOverlayStyle.darkForeground
            : MapOverlayStyle.allSlate;
      case SpotFilter.shelteredOnly:
        return isDark
            ? MapOverlayStyle.darkSecureViolet
            : MapOverlayStyle.secureViolet;
      case SpotFilter.garagesOnly:
        return isDark
            ? MapOverlayStyle.darkGarageCopper
            : MapOverlayStyle.garageCopper;
      case SpotFilter.corralsOnly:
        return isDark
            ? MapOverlayStyle.darkCorralGreen
            : MapOverlayStyle.corralGreen;
      case SpotFilter.sidewalkRacksOnly:
        return isDark
            ? MapOverlayStyle.darkAccentBlue
            : MapOverlayStyle.brandBlue;
    }
  }

  String _filterLoadingText(SpotFilter filter, {SecurityTier? tier}) {
    switch (filter) {
      case SpotFilter.all:
        return 'Loading spots…';
      case SpotFilter.shelteredOnly:
        if (tier == SecurityTier.enclosedPod) return 'Loading Pods…';
        if (tier == SecurityTier.coveredShelter) return 'Loading Shelters…';
        return 'Loading Sheltered…';
      case SpotFilter.garagesOnly:
        return 'Loading Garages…';
      case SpotFilter.corralsOnly:
        return 'Loading Bike Corrals…';
      case SpotFilter.sidewalkRacksOnly:
        return 'Loading Sidewalk Racks…';
    }
  }

  void _beginFilteringIndicator(String label) {
    _renderFallbackTimer?.cancel();
    _renderFallbackTimer = null;
    if (!mounted) return;
    if (!_isFilteringSpots || _filterLoadingLabel != label) {
      setState(() {
        _isFilteringSpots = true;
        _filterLoadingLabel = label;
      });
    }
  }

  void _scheduleRenderFallback({required Duration timeout}) {
    _renderFallbackTimer?.cancel();
    _renderFallbackTimer = Timer(timeout, () {
      _renderFallbackTimer = null;
      _pendingSourceIds.clear();
      _completePendingRender();
    });
  }

  void _completePendingRender() {
    if (_sourceUpdatesInFlight || _pendingSourceIds.isNotEmpty) return;
    _renderFallbackTimer?.cancel();
    _renderFallbackTimer = null;
    if (!mounted) return;
    if (_isLoading || _isFilteringSpots) {
      setState(() {
        _isLoading = false;
        _isFilteringSpots = false;
      });
    }
  }

  Future<void> _applyRegularClusterStyle(
    mapbox.MapboxMap map,
    SpotFilter filter,
  ) async {
    try {
      if (await map.styleLayerExists(_spotsClusterLayerId)) {
        await map.setStyleLayerProperty(
          _spotsClusterLayerId,
          'circle-color',
          _regularClusterColorExpression(filter),
        );
      }
      if (await map.styleLayerExists(_spotsCountLayerId)) {
        await map.setStyleLayerProperty(
          _spotsCountLayerId,
          'text-color',
          _regularClusterTextColor(filter).toARGB32(),
        );
      }
    } catch (error) {
      debugPrint('Error styling regular cluster layer: $error');
    }
  }

  Future<void> _applySecureClusterStyle(
    mapbox.MapboxMap map,
    SpotFilter filter,
  ) async {
    try {
      if (await map.styleLayerExists(_secureSpotsClusterLayerId)) {
        await map.setStyleLayerProperty(
          _secureSpotsClusterLayerId,
          'circle-color',
          _secureClusterColorExpression(filter),
        );
      }
      if (await map.styleLayerExists(_secureSpotsCountLayerId)) {
        await map.setStyleLayerProperty(
          _secureSpotsCountLayerId,
          'text-color',
          _secureClusterTextColor(filter).toARGB32(),
        );
      }
    } catch (error) {
      debugPrint('Error styling secure cluster layer: $error');
    }
  }

  Future<String> _secureUriForActiveFilter(
    SpotFilter filter, {
    SecurityTier? tier,
  }) {
    if (filter == SpotFilter.garagesOnly) {
      return _secureSpotsRepository.getGeoJsonUriForTier(
        SecurityTier.staffedGarage,
      );
    }
    return _secureSpotsRepository.getGeoJsonUriForSheltered(
      subTier: filter == SpotFilter.shelteredOnly ? tier : null,
    );
  }

  Future<void> _onFilterSelected(SpotFilter filter) async {
    if (filter == _activeFilter) return;
    final previousFilter = _activeFilter;
    final previousSecureTier = _activeSecureTier;
    setState(() {
      _activeFilter = filter;
      if (filter.isSecureOnlyOverlay) {
        _selectedSpot = null;
      } else if (filter == SpotFilter.corralsOnly ||
          filter == SpotFilter.sidewalkRacksOnly) {
        _selectedSecureSpot = null;
      } else if (_selectedSecureSpot?.securityTier ==
          SecurityTier.staffedGarage) {
        _selectedSecureSpot = null;
      }
      _detailsSheetHeight = 0.0;
    });
    unawaited(_analyticsService.logMapFilterChanged(filter: filter.wireValue));

    if (filter == SpotFilter.shelteredOnly) {
      unawaited(
        _analyticsService.logSecureLayerToggled(
          enabled: true,
          tierFilter: _activeSecureTier?.wireValue ?? 'sheltered',
        ),
      );
    } else if (filter == SpotFilter.garagesOnly) {
      unawaited(
        _analyticsService.logSecureLayerToggled(
          enabled: true,
          tierFilter: SecurityTier.staffedGarage.wireValue,
        ),
      );
    } else if (previousFilter.isSecureOnlyOverlay) {
      unawaited(
        _analyticsService.logSecureLayerToggled(
          enabled: false,
          tierFilter: previousFilter == SpotFilter.garagesOnly
              ? SecurityTier.staffedGarage.wireValue
              : (previousSecureTier?.wireValue ?? 'sheltered'),
        ),
      );
    }

    if (!filter.showsRegularLayer) {
      unawaited(_updateSelectedSpotHighlight(null));
    }
    if (!filter.showsSecureLayer ||
        (filter == SpotFilter.all &&
            _selectedSecureSpot?.securityTier == SecurityTier.staffedGarage)) {
      unawaited(_updateSelectedSecureSpotHighlight(null));
    }

    final map = _mapboxMap;
    final showRegular = filter.showsRegularLayer;
    final showSecure = filter.showsSecureLayer;

    _sourceUpdatesInFlight = true;
    var scheduledSourceRender = false;
    if (map != null) {
      _beginFilteringIndicator(
        _filterLoadingText(filter, tier: _activeSecureTier),
      );
    }

    try {
      await _setLayerGroupVisibility(
        showRegular: showRegular,
        showSecure: showSecure,
      );
      if (!mounted || _activeFilter != filter) return;
      if (map != null) {
        if (showRegular) {
          await _applyRegularClusterStyle(map, filter);
        }
        if (showSecure) {
          await _applySecureClusterStyle(map, filter);
        }
      }
      if (!mounted || _activeFilter != filter) return;

      if (showRegular) {
        final didUpdateRegular = await _applyFilterToMap(
          filter,
          manageIndicator: false,
        );
        scheduledSourceRender = scheduledSourceRender || didUpdateRegular;
      }
      if (!mounted || _activeFilter != filter) return;

      if (showSecure) {
        final didUpdateSecure = await _applySecureSliceToMap(
          filter,
          tier: _activeSecureTier,
          manageIndicator: false,
        );
        scheduledSourceRender = scheduledSourceRender || didUpdateSecure;
      }
    } finally {
      _sourceUpdatesInFlight = false;
      if (scheduledSourceRender && _mapboxMap != null) {
        _scheduleRenderFallback(timeout: const Duration(milliseconds: 4000));
      } else {
        _pendingSourceIds.clear();
        _completePendingRender();
      }
    }
  }

  Future<void> _onSecureTierSelected(SecurityTier? tier) async {
    if (tier == _activeSecureTier) return;
    setState(() {
      _activeSecureTier = tier;
    });
    unawaited(
      _analyticsService.logSecureLayerToggled(
        enabled: true,
        tierFilter: tier?.wireValue ?? 'sheltered',
      ),
    );
    if (_activeFilter == SpotFilter.shelteredOnly) {
      await _applySecureSliceToMap(SpotFilter.shelteredOnly, tier: tier);
    }
  }

  Future<void> _setLayerGroupVisibility({
    required bool showRegular,
    required bool showSecure,
  }) async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    final regularVisibility = showRegular ? 'visible' : 'none';
    final secureVisibility = showSecure ? 'visible' : 'none';
    for (final layerId in <String>[
      _spotsClusterLayerId,
      _spotsCountLayerId,
      _spotsSinglesLayerId,
    ]) {
      try {
        if (await map.styleLayerExists(layerId)) {
          await map.setStyleLayerProperty(
            layerId,
            'visibility',
            regularVisibility,
          );
        }
      } catch (error) {
        debugPrint('Error toggling visibility for $layerId: $error');
      }
    }
    for (final layerId in <String>[
      _secureSpotsClusterLayerId,
      _secureSpotsCountLayerId,
      _secureSpotsSinglesLayerId,
    ]) {
      try {
        if (await map.styleLayerExists(layerId)) {
          await map.setStyleLayerProperty(
            layerId,
            'visibility',
            secureVisibility,
          );
        }
      } catch (error) {
        debugPrint('Error toggling visibility for $layerId: $error');
      }
    }
  }

  Future<bool> _applySecureSliceToMap(
    SpotFilter filter, {
    SecurityTier? tier,
    bool manageIndicator = true,
  }) async {
    final requestToken = ++_secureFilterRequestToken;
    final effectiveTier = filter == SpotFilter.shelteredOnly ? tier : null;
    if (manageIndicator) {
      _sourceUpdatesInFlight = true;
      if (_mapboxMap != null) {
        _beginFilteringIndicator(
          _filterLoadingText(filter, tier: effectiveTier),
        );
      }
    }
    var updatedSource = false;
    try {
      final rawUri = await _secureUriForActiveFilter(
        filter,
        tier: effectiveTier,
      );
      final uri = await _resolveMapSourceUri(rawUri);
      final map = _mapboxMap;
      if (!mounted ||
          map == null ||
          requestToken != _secureFilterRequestToken ||
          _activeFilter != filter ||
          (filter == SpotFilter.shelteredOnly &&
              _activeSecureTier != effectiveTier)) {
        return false;
      }
      if (uri == _lastAppliedSecureUri) {
        return false;
      }
      if (await map.styleSourceExists(_secureSpotsSourceId)) {
        _lastAppliedSecureUri = uri;
        _pendingSourceIds.add(_secureSpotsSourceId);
        updatedSource = true;
        await map.setStyleSourceProperty(_secureSpotsSourceId, 'data', uri);
      }
      return updatedSource;
    } catch (error) {
      _pendingSourceIds.remove(_secureSpotsSourceId);
      debugPrint(
        'Error applying secure parking filter ${filter.wireValue}/${effectiveTier?.wireValue ?? 'sheltered'}: $error',
      );
      if (mounted &&
          requestToken == _secureFilterRequestToken &&
          _activeFilter == filter) {
        _showStatusMessage(
          'Unable to update sheltered/garage filter. Please try again.',
        );
      }
      return false;
    } finally {
      if (manageIndicator) {
        _sourceUpdatesInFlight = false;
        if (updatedSource && _mapboxMap != null) {
          _scheduleRenderFallback(timeout: const Duration(milliseconds: 4000));
        } else {
          _pendingSourceIds.remove(_secureSpotsSourceId);
          _completePendingRender();
        }
      }
    }
  }

  Future<String> _resolveMapSourceUri(String uri) {
    if (widget.skipPlatformInit) {
      return Future<String>.value(uri);
    }
    return _localGeoJsonServer.resolveFileUri(uri);
  }

  Future<bool> _applyFilterToMap(
    SpotFilter filter, {
    bool manageIndicator = true,
  }) async {
    final requestToken = ++_filterRequestToken;
    if (manageIndicator) {
      _sourceUpdatesInFlight = true;
      if (_mapboxMap != null) {
        _beginFilteringIndicator(_filterLoadingText(filter));
      }
    }
    var updatedSource = false;
    try {
      final rawUri = await _spotsRepository.getGeoJsonUriForFilter(filter);
      final uri = await _resolveMapSourceUri(rawUri);
      final map = _mapboxMap;
      if (!mounted ||
          map == null ||
          requestToken != _filterRequestToken ||
          _activeFilter != filter) {
        return false;
      }
      if (uri == _lastAppliedSpotsUri) {
        return false;
      }
      if (await map.styleSourceExists(_spotsSourceId)) {
        _lastAppliedSpotsUri = uri;
        _pendingSourceIds.add(_spotsSourceId);
        updatedSource = true;
        await map.setStyleSourceProperty(_spotsSourceId, 'data', uri);
      }
      return updatedSource;
    } catch (error) {
      _pendingSourceIds.remove(_spotsSourceId);
      debugPrint('Error applying spot filter ${filter.wireValue}: $error');
      if (mounted &&
          requestToken == _filterRequestToken &&
          _activeFilter == filter) {
        _showStatusMessage(
          'Unable to update bike parking filter. Please try again.',
        );
      }
      return false;
    } finally {
      if (manageIndicator) {
        _sourceUpdatesInFlight = false;
        if (updatedSource && _mapboxMap != null) {
          _scheduleRenderFallback(timeout: const Duration(milliseconds: 4000));
        } else {
          _pendingSourceIds.remove(_spotsSourceId);
          _completePendingRender();
        }
      }
    }
  }

  Future<void> _reloadStyle(String styleUri) async {
    final map = _mapboxMap;
    if (!mounted || map == null) return;
    _lastAppliedSpotsUri = null;
    _lastAppliedSecureUri = null;
    _pendingSourceIds.clear();
    if (mounted && !_isLoading) {
      setState(() {
        _isLoading = true;
      });
    }
    try {
      await map.loadStyleURI(styleUri);
      if (!mounted || _mapboxMap == null) return;
      await _installSpotsLayersIfNeeded();
    } catch (error) {
      debugPrint('Error reloading map style: $error');
      _completePendingRender();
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
      if (!activeFilter.showsRegularLayer) return;
      final requestToken = ++_filterRequestToken;
      _sourceUpdatesInFlight = true;
      var updatedSource = false;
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
        if (await currentMap.styleSourceExists(_spotsSourceId)) {
          _beginFilteringIndicator('Refreshing spots…');
          _lastAppliedSpotsUri = uriToApply;
          _pendingSourceIds.add(_spotsSourceId);
          updatedSource = true;
          await currentMap.setStyleSourceProperty(
            _spotsSourceId,
            'data',
            uriToApply,
          );
        }
      } catch (error) {
        _pendingSourceIds.remove(_spotsSourceId);
        debugPrint('Error updating spots GeoJSON source: $error');
      } finally {
        _sourceUpdatesInFlight = false;
        if (updatedSource && _mapboxMap != null) {
          _scheduleRenderFallback(timeout: const Duration(milliseconds: 4000));
        } else {
          _completePendingRender();
        }
      }
    });

    await _secureSpotsUpdatedSubscription?.cancel();
    _secureSpotsUpdatedSubscription = _secureSpotsRepository
        .onSecureSpotsUpdated
        .listen((_) async {
          final map = _mapboxMap;
          if (!mounted || map == null) return;
          final activeFilter = _activeFilter;
          final activeTier = _activeSecureTier;
          if (!activeFilter.showsSecureLayer) return;
          final requestToken = ++_secureFilterRequestToken;
          _sourceUpdatesInFlight = true;
          var updatedSource = false;
          try {
            final rawUriToApply = await _secureUriForActiveFilter(
              activeFilter,
              tier: activeTier,
            );
            final uriToApply = await _resolveMapSourceUri(rawUriToApply);
            final currentMap = _mapboxMap;
            if (!mounted ||
                currentMap == null ||
                requestToken != _secureFilterRequestToken ||
                _activeFilter != activeFilter ||
                (activeFilter == SpotFilter.shelteredOnly &&
                    _activeSecureTier != activeTier)) {
              return;
            }
            if (await currentMap.styleSourceExists(_secureSpotsSourceId)) {
              _beginFilteringIndicator('Refreshing spots…');
              _lastAppliedSecureUri = uriToApply;
              _pendingSourceIds.add(_secureSpotsSourceId);
              updatedSource = true;
              await currentMap.setStyleSourceProperty(
                _secureSpotsSourceId,
                'data',
                uriToApply,
              );
            }
          } catch (error) {
            _pendingSourceIds.remove(_secureSpotsSourceId);
            debugPrint('Error updating secure spots GeoJSON source: $error');
          } finally {
            _sourceUpdatesInFlight = false;
            if (updatedSource && _mapboxMap != null) {
              _scheduleRenderFallback(
                timeout: const Duration(milliseconds: 4000),
              );
            } else {
              _completePendingRender();
            }
          }
        });

    _styleLoadFallbackTimer?.cancel();
    _styleLoadFallbackTimer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted && _mapboxMap != null) {
        unawaited(_installSpotsLayersIfNeeded());
      }
    });
    _lastSyncCheckAt = DateTime.now();
    unawaited(_spotsRepository.syncRemoteSpotsInBackground());
    unawaited(_secureSpotsRepository.syncRemoteSpotsInBackground());
    if (_nyc311TicketsRepository != null) {
      unawaited(_nyc311TicketsRepository!.syncInBackground());
    }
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
    final showRegular = initialFilter.showsRegularLayer;
    final showSecure = initialFilter.showsSecureLayer;
    final regularFilter = showRegular ? initialFilter : SpotFilter.all;
    final regularVisibility = showRegular
        ? mapbox.Visibility.VISIBLE
        : mapbox.Visibility.NONE;
    final secureVisibility = showSecure
        ? mapbox.Visibility.VISIBLE
        : mapbox.Visibility.NONE;
    _lastAppliedSpotsUri = null;
    _lastAppliedSecureUri = null;
    _pendingSourceIds.clear();
    _sourceUpdatesInFlight = true;
    try {
      final rawInitialUri = await _spotsRepository.getGeoJsonUriForFilter(
        regularFilter,
      );
      final initialUri = await _resolveMapSourceUri(rawInitialUri);
      if (!mounted || _mapboxMap == null) return;

      try {
        if (await map.styleSourceExists(_spotsSourceId)) {
          _sourceUpdatesInFlight = false;
          _completePendingRender();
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
      _lastAppliedSpotsUri = initialUri;
      if (showRegular) {
        _pendingSourceIds.add(_spotsSourceId);
      }
      if (!mounted || _mapboxMap == null) return;

      await map.addLayer(
        mapbox.CircleLayer(
          id: _spotsClusterLayerId,
          sourceId: _spotsSourceId,
          filter: ['has', 'point_count'],
          circleColorExpression: _regularClusterColorExpression(regularFilter),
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
          visibility: regularVisibility,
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
          textColor: _regularClusterTextColor(regularFilter).toARGB32(),
          visibility: regularVisibility,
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
          visibility: regularVisibility,
        ),
      );
      if (!mounted || _mapboxMap == null) return;

      try {
        final rawSecureUri = await _secureUriForActiveFilter(
          initialFilter,
          tier: _activeSecureTier,
        );
        final secureUri = await _resolveMapSourceUri(rawSecureUri);
        if (!mounted || _mapboxMap == null) return;

        await map.addSource(
          mapbox.GeoJsonSource(
            id: _secureSpotsSourceId,
            data: secureUri,
            cluster: true,
            clusterRadius: 44,
            clusterMaxZoom: 13,
          ),
        );
        _lastAppliedSecureUri = secureUri;
        if (showSecure) {
          _pendingSourceIds.add(_secureSpotsSourceId);
        }
        await map.addLayer(
          mapbox.CircleLayer(
            id: _secureSpotsClusterLayerId,
            sourceId: _secureSpotsSourceId,
            filter: ['has', 'point_count'],
            circleColorExpression: _secureClusterColorExpression(initialFilter),
            circleRadiusExpression: [
              'step',
              ['get', 'point_count'],
              17.0,
              20,
              22.0,
              100,
              27.0,
            ],
            circleOpacity: 0.92,
            circleStrokeWidth: 2.0,
            circleStrokeColor: ParkingMapScreen.clusterHaloColor.toARGB32(),
            circleStrokeOpacity: 0.95,
            visibility: secureVisibility,
          ),
        );
        await map.addLayer(
          mapbox.SymbolLayer(
            id: _secureSpotsCountLayerId,
            sourceId: _secureSpotsSourceId,
            filter: ['has', 'point_count'],
            textFieldExpression: ['get', 'point_count_abbreviated'],
            textFont: ['DIN Offc Pro Medium', 'Arial Unicode MS Bold'],
            textSize: 12.5,
            textColor: _secureClusterTextColor(initialFilter).toARGB32(),
            visibility: secureVisibility,
          ),
        );
        final selectedSecureId = _selectedSecureSpot?.secureId;
        await map.addLayer(
          mapbox.CircleLayer(
            id: _secureSpotsSinglesLayerId,
            sourceId: _secureSpotsSourceId,
            filter: [
              '!',
              ['has', 'point_count'],
            ],
            circleColorExpression: [
              'match',
              ['get', 'security_tier'],
              'enclosed_pod',
              '#6D28D9',
              'covered_shelter',
              '#7C3AED',
              '#9A3412',
            ],
            circleRadiusExpression: _secureSinglesRadiusExpression(
              selectedSecureId,
            ),
            circleOpacity: 0.95,
            circleStrokeWidth: selectedSecureId == null ? 2.25 : null,
            circleStrokeWidthExpression: selectedSecureId == null
                ? null
                : (_secureSinglesStrokeWidthProperty(selectedSecureId)
                      as List<Object>),
            circleStrokeColor: Colors.white.toARGB32(),
            circleStrokeOpacity: 0.98,
            visibility: secureVisibility,
          ),
        );
      } catch (error) {
        _pendingSourceIds.remove(_secureSpotsSourceId);
        debugPrint('Error installing secure parking layers: $error');
      }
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
    } finally {
      _sourceUpdatesInFlight = false;
      if (_pendingSourceIds.isNotEmpty && _mapboxMap != null) {
        _scheduleRenderFallback(timeout: const Duration(milliseconds: 4500));
      } else {
        _completePendingRender();
      }
    }
  }

  void _registerMapInteractions(mapbox.MapboxMap map) {
    try {
      map.removeInteraction(_clusterTapInteractionId);
    } catch (_) {}
    try {
      map.removeInteraction(_singleSpotTapInteractionId);
    } catch (_) {}
    try {
      map.removeInteraction(_secureClusterTapInteractionId);
    } catch (_) {}
    try {
      map.removeInteraction(_secureSingleTapInteractionId);
    } catch (_) {}

    map.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: _spotsClusterLayerId),
        radius: defaultTargetPlatform == TargetPlatform.android ? 8.0 : 6.0,
        (feature, tapContext) async {
          final activeMap = _mapboxMap;
          if (!mounted || activeMap == null) return;
          await _handleClusterTap(
            activeMap,
            feature,
            tapContext,
            sourceId: _spotsSourceId,
          );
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

    map.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: _secureSpotsClusterLayerId),
        radius: defaultTargetPlatform == TargetPlatform.android ? 8.0 : 6.0,
        (feature, tapContext) async {
          final activeMap = _mapboxMap;
          if (!mounted || activeMap == null) return;
          await _handleClusterTap(
            activeMap,
            feature,
            tapContext,
            sourceId: _secureSpotsSourceId,
          );
        },
      ),
      interactionID: _secureClusterTapInteractionId,
    );

    map.addInteraction(
      mapbox.TapInteraction(
        mapbox.FeaturesetDescriptor(layerId: _secureSpotsSinglesLayerId),
        radius: defaultTargetPlatform == TargetPlatform.android ? 18.0 : 16.0,
        (feature, tapContext) {
          if (!mounted) return;
          final secureSpot = SecureSpot.fromJson(
            feature.properties,
            geometry: feature.geometry,
          );
          _selectSecureSpot(secureSpot);
        },
      ),
      interactionID: _secureSingleTapInteractionId,
    );
  }

  Future<void> _handleClusterTap(
    mapbox.MapboxMap map,
    mapbox.FeaturesetFeature feature,
    mapbox.MapContentGestureContext tapContext, {
    String sourceId = _spotsSourceId,
  }) async {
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
          sourceId,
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

  void _onSourceDataLoaded(mapbox.SourceDataLoadedEventData eventData) {
    if (eventData.loaded == false) return;
    if (_pendingSourceIds.remove(eventData.id)) {
      _completePendingRender();
    }
  }

  Future<void> _onMapIdle(mapbox.MapIdleEventData eventData) async {
    debugPrint('Map Idle');
    if (!_sourceUpdatesInFlight && _pendingSourceIds.isNotEmpty) {
      _pendingSourceIds.clear();
      _completePendingRender();
    }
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
        _hasSelectedSheet && !compactLandscape && compactHeader;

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
          onSourceDataLoadedListener: _onSourceDataLoaded,
          onMapIdleListener: _onMapIdle,
          onMapLoadErrorListener: (event) {
            debugPrint('Mapbox load error: ${event.type} - ${event.message}');
            final sourceId = event.sourceId;
            if (event.type == mapbox.MapLoadErrorType.SOURCE &&
                sourceId != null &&
                _pendingSourceIds.remove(sourceId)) {
              _completePendingRender();
            }
          },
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
    final sheetReserve = (_hasSelectedSheet && !compactLandscape)
        ? _detailsSheetHeight + 10.0
        : 0.0;
    final rightControlsBottom = math
        .max(baseBottom, sheetReserve)
        .clamp(baseBottom, maxBottom);
    final compactSheetMaxHeight = (compactLandscape || compactPortraitSheetOpen)
        ? math.max(120.0, screenSize.height - filterReserve - 12.0)
        : null;

    return PopScope(
      canPop: !_hasSelectedSheet,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _hasSelectedSheet) {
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
                  if (!_isLoading && _hasSelectedSheet)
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
                                                  if (_activeFilter
                                                      .showsShelteredSubcategories) ...[
                                                    const SizedBox(width: 4),
                                                    Semantics(
                                                      sortKey:
                                                          const OrdinalSortKey(
                                                            1.25,
                                                          ),
                                                      container: true,
                                                      explicitChildNodes: true,
                                                      child: FocusTraversalOrder(
                                                        order:
                                                            const NumericFocusOrder(
                                                              1.25,
                                                            ),
                                                        child: SecureTierFilterBar(
                                                          selectedTier:
                                                              _activeSecureTier,
                                                          onTierSelected:
                                                              _onSecureTierSelected,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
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
                                                if (_activeFilter
                                                    .showsShelteredSubcategories)
                                                  Semantics(
                                                    sortKey:
                                                        const OrdinalSortKey(
                                                          1.25,
                                                        ),
                                                    container: true,
                                                    explicitChildNodes: true,
                                                    child: FocusTraversalOrder(
                                                      order:
                                                          const NumericFocusOrder(
                                                            1.25,
                                                          ),
                                                      child: SecureTierFilterBar(
                                                        selectedTier:
                                                            _activeSecureTier,
                                                        onTierSelected:
                                                            _onSecureTierSelected,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                    ),
                                    if (_isFilteringSpots && !_isLoading) ...[
                                      const SizedBox(height: 6),
                                      Padding(
                                        padding: EdgeInsets.only(
                                          left: 12,
                                          right: compactLandscape
                                              ? (isIOS ? 68.0 : 72.0)
                                              : 12,
                                        ),
                                        child: _buildFilterLoadingPill(
                                          isIOS: isIOS,
                                          isDark: isDark,
                                        ),
                                      ),
                                    ],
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
                          if (_selectedSpot != null ||
                              _selectedSecureSpot != null)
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
                                      child: _selectedSecureSpot != null
                                          ? SecureSpotDetailsSheet(
                                              secureSpot: _selectedSecureSpot!,
                                              maxHeight: compactSheetMaxHeight,
                                              isSaved: _savedSpotsRepository
                                                  .isSaved(
                                                    _selectedSecureSpot!
                                                        .secureId,
                                                  ),
                                              onToggleSaved: () => unawaited(
                                                _toggleSavedSpot(
                                                  _selectedSecureSpot!
                                                      .toParkingSpot(),
                                                ),
                                              ),
                                              onOpenBookingPressed:
                                                  _selectedSecureSpot!
                                                          .bookingUrl ==
                                                      null
                                                  ? null
                                                  : () => SecureBookingLauncher
                                                        .launchBookingUrl(
                                                          context,
                                                          spot:
                                                              _selectedSecureSpot!,
                                                          analytics:
                                                              _analyticsService,
                                                          onErrorMessage:
                                                              _showStatusMessage,
                                                        ),
                                              onStreetViewPressed: () =>
                                                  StreetViewLauncher.launchStreetView(
                                                    context,
                                                    spot: _selectedSecureSpot!
                                                        .toParkingSpot(),
                                                    analytics:
                                                        _analyticsService,
                                                    onErrorMessage:
                                                        _showStatusMessage,
                                                  ),
                                              onNavigatePressed: () =>
                                                  SpotDirectionsLauncher
                                                      .launchDirections(
                                                        context,
                                                        spot:
                                                            _selectedSecureSpot!
                                                                .toParkingSpot(),
                                                        analytics:
                                                            _analyticsService,
                                                        onErrorMessage:
                                                            _showStatusMessage,
                                                      ),
                                              onClose: _dismissSelectedSpot,
                                            )
                                          : SpotDetailsSheet(
                                              parkingSpot: _selectedSpot!,
                                              maxHeight: compactSheetMaxHeight,
                                              isSaved: _savedSpotsRepository
                                                  .isSaved(
                                                    _selectedSpot!.siteId,
                                                  ),
                                              onToggleSaved: () => unawaited(
                                                _toggleSavedSpot(
                                                  _selectedSpot!,
                                                ),
                                              ),
                                              onStreetViewPressed: () =>
                                                  StreetViewLauncher.launchStreetView(
                                                    context,
                                                    spot: _selectedSpot!,
                                                    analytics:
                                                        _analyticsService,
                                                    onErrorMessage:
                                                        _showStatusMessage,
                                                  ),
                                              collapsedStatusBadge:
                                                  _crowdReportService != null ||
                                                      _selectedSpotTickets
                                                          .isNotEmpty
                                                  ? SpotCommunityStatusBadge(
                                                      summary:
                                                          _selectedSpotCommunityState
                                                              ?.summary ??
                                                          SpotCommunitySummary.empty(
                                                            _selectedSpot!
                                                                .siteId,
                                                          ),
                                                      openTicket:
                                                          _selectedSpotTickets
                                                              .isNotEmpty
                                                          ? _selectedSpotTickets
                                                                .first
                                                          : null,
                                                    )
                                                  : null,
                                              expandedCommunitySection:
                                                  _crowdReportService != null ||
                                                      _nyc311TicketsRepository !=
                                                          null
                                                  ? SpotCommunityStatusSection(
                                                      summary:
                                                          _selectedSpotCommunityState
                                                              ?.summary ??
                                                          SpotCommunitySummary.empty(
                                                            _selectedSpot!
                                                                .siteId,
                                                          ),
                                                      userVote:
                                                          _selectedSpotCommunityState
                                                              ?.userVote,
                                                      openTicket:
                                                          _selectedSpotTickets
                                                              .isNotEmpty
                                                          ? _selectedSpotTickets
                                                                .first
                                                          : null,
                                                      isSubmitting:
                                                          _isSubmittingCommunityReport,
                                                      feedbackMessage:
                                                          _communityFeedbackMessage,
                                                      onVoteSelected: (status) =>
                                                          unawaited(
                                                            _submitCommunityVote(
                                                              _selectedSpot!,
                                                              status,
                                                            ),
                                                          ),
                                                      onAddPhotoPressed: () =>
                                                          unawaited(
                                                            _pickAndUploadRackPhoto(
                                                              _selectedSpot!,
                                                            ),
                                                          ),
                                                      onReportToDotPressed: () =>
                                                          _openNycDotReportSheet(
                                                            _selectedSpot!,
                                                          ),
                                                      onFlagPhoto: (reason) =>
                                                          unawaited(
                                                            _flagCommunityPhoto(
                                                              _selectedSpot!,
                                                              reason,
                                                            ),
                                                          ),
                                                    )
                                                  : null,
                                              onNavigatePressed: () =>
                                                  SpotDirectionsLauncher
                                                      .launchDirections(
                                                        context,
                                                        spot: _selectedSpot!,
                                                        analytics:
                                                            _analyticsService,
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

  Widget _buildFilterLoadingPill({
    required bool isIOS,
    required bool isDark,
  }) {
    final surfaceColor = MapOverlayStyle.surfaceColor(isDark: isDark);
    final foregroundColor = MapOverlayStyle.foregroundColor(isDark: isDark);
    final borderColor = MapOverlayStyle.borderColor(isDark: isDark);
    final accentColor = _filterAccentColor(_activeFilter, isDark: isDark);
    final baseStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle.copyWith(fontSize: 13)
        : (Theme.of(context).textTheme.labelMedium ??
              const TextStyle(fontSize: 13));
    final textStyle = baseStyle.copyWith(
      color: foregroundColor,
      fontWeight: FontWeight.w600,
    );

    final spinner = ExcludeSemantics(
      child: isIOS
          ? CupertinoActivityIndicator(radius: 7, color: accentColor)
          : SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2.0,
                color: accentColor,
              ),
            ),
    );

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          spinner,
          const SizedBox(width: 8),
          Flexible(child: Text(_filterLoadingLabel, style: textStyle)),
        ],
      ),
    );

    return Semantics(
      key: const ValueKey('mapFilterLoadingPill'),
      container: true,
      liveRegion: true,
      label: _filterLoadingLabel,
      child: isIOS
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor, width: 1.0),
                boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
              ),
              child: content,
            )
          : Material(
              color: surfaceColor,
              elevation: 2.0,
              shadowColor: MapOverlayStyle.materialShadowColor(isDark: isDark),
              shape: StadiumBorder(
                side: BorderSide(color: borderColor, width: 1.0),
              ),
              clipBehavior: Clip.antiAlias,
              child: content,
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
