# BikeSpotNYC Architecture Blueprint

## Overview
BikeSpotNYC is a cross-platform Flutter application (`com.visokolov.bikespotnyc`, current version `1.3.0+19`) that helps NYC cyclists locate public bicycle parking racks and corrals on an interactive map and launch turn-by-turn navigation to a selected spot.

For active priorities and feature designs, see [docs/roadmap.md](./docs/roadmap.md) and [docs/specs/](./docs/specs/_template.md). For engineering rules and Gitflow conventions, see [AGENTS.md](./AGENTS.md).

## Current Implementation (`v1.3.0+19`)
- **App Entry & Telemetry (`lib/main.dart`):** Initializes Firebase (`bikespot-nyc`), wires `FirebaseCrashlytics` for fatal Flutter and platform dispatcher errors, provides `AnalyticsService` (`[FirebaseAnalyticsSink()]`) and `SpotsRepository` via `MultiProvider` (`provider`), and renders a platform-adaptive shell (`CupertinoApp` on iOS, `MaterialApp` light/dark on Android) with high-contrast primary brand color `MyApp.primaryColor` (`#0056B3`).
- **Centralized Multi-Sink Analytics (`lib/core/analytics/analytics_service.dart`):** Defines `AnalyticsSink`, `FirebaseAnalyticsSink`, and `AnalyticsService` with per-sink sync/async error isolation. Logs `parking_details` (`borough`, `site_id`, `rack_type`) once per rack tap inside `_navigateToDetails(ParkingSpot)` and `navigation` (`borough`, `site_id`, `rack_type`) once on Navigate tap inside `_showMapSelection`—never inside `Widget.build()`.
- **Offline-First Repository & Background Sync (`lib/core/data/spots_repository.dart`):**
  - `getInitialGeoJsonUri()` immediately returns cached `${appSupportDir}/bike_spots.geojson` or atomically seeds `36,812` spots from bundled `assets/spots.geojson` via `.seed.tmp` rename with zero network calls.
  - `syncRemoteSpotsInBackground()` asynchronously checks Firebase Storage `/files/bike_spots.geojson` `metadata.updated` against `SharedPreferences` `last_updated_timestamp`, downloads updates via `.download.tmp` atomic rename, and broadcasts updated URIs on `onSpotsUpdated`.
  - `_cleanupLegacyDatabase()` performs one-time cleanup of legacy `sqflite` `parking_spots.db`.
  - `LocalGeoJsonServer` (`lib/core/data/local_geojson_server.dart`) serves local GeoJSON files offline over `127.0.0.1` loopback (`network_security_config.xml`) on Android so Mapbox Maps SDK v11 renders all spots/corrals without `file://` URL or binder-limit failures.
- **Models (`lib/core/models/parking_spot.dart`, `lib/core/models/rack_type.dart`):** Parses GeoJSON properties (`site_id`, `borough`, `racktype`, numeric/string coordinates) and maps 9 named `RackType` variants plus `other` to Android-compatible baseline JPEG/WebP imagery under `assets/images/racks/`.
- **Interactive Map (`lib/features/map/parking_map_screen.dart`, `lib/features/map/widgets/adaptive_fab.dart`):** Configures `MapboxOptions.setAccessToken` in `initState()`, renders NYC bike parking on `mapbox_maps_flutter` (`GeoJsonSource` `"spots"` with `cluster: true`, `spots-cluster`, `spots-count`, and `spots-singles` layers, `single-spot-tap` / `spots-cluster-tap` handlers), refreshes live on `onSpotsUpdated`, uses `Semantics(liveRegion: true)` for loading state, and tracks user location via `geolocator` and an accessible `AdaptiveFab`.
- **Spot Details & Directions (`lib/features/spot_details/parking_spot_details.dart`, `lib/features/spot_details/widgets/adaptive_details_body.dart`):** Scrollable (`SingleChildScrollView`), WCAG AA accessible detail view (`Semantics(header: true)` on `siteId`, fallback `'Rack photo unavailable'` image semantics, `>=44x44` pt iOS / `>=48x48` dp Android tap targets, `2.0x` text-scale safe) opening turn-by-turn directions via `map_launcher` (`CupertinoActionSheet` on iOS) and `geo:` URI via `url_launcher` with `map_launcher` fallback on Android.
- **iOS Native Measurement Linkage (`ios/Runner.xcodeproj/project.pbxproj`):** SwiftPM integration with `OTHER_LDFLAGS = ("$(inherited)", "-ObjC", "-lc++")` across `Debug`, `Release`, and `Profile` so `GoogleAdsOnDeviceConversion` links cleanly with Firebase Analytics (keeping `AdSupport.framework` unlinked until `P2.9` ATT).
- **Automated Verification (`test/`):** `93` unit, widget, and WCAG accessibility tests covering `AnalyticsService`, `LocalGeoJsonServer`, `SpotsRepository`, `SpotDetailsSheet`/`ParkingSpotDetails`, `SpotFilterBar`/`ParkingMapScreen`, and `ReviewPromptDialog`.

## Modular Layout (For Parallel Feature Development)
Features and shared core modules are isolated so concurrent worktrees avoid merge conflicts:
```text
lib/
├── core/
│   ├── analytics/         # AnalyticsService & AnalyticsSink implementations
│   ├── data/              # SpotsRepository & Firebase Storage sync
│   └── models/            # ParkingSpot, RackType
├── features/
│   ├── map/               # ParkingMapScreen & AdaptiveFab
│   ├── spot_details/      # ParkingSpotDetails & AdaptiveDetailsBody
│   └── <new_feature>/     # Isolated feature slices (review prompt, search, filters, saved spots)
└── main.dart
```
