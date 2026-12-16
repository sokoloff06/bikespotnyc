# BikeSpotNYC Architecture Blueprint

## Overview
BikeSpotNYC is a cross-platform Flutter application (`com.visokolov.bikespotnyc`, current version `1.1.4+13`) that helps NYC cyclists locate public bicycle parking racks on an interactive map and launch turn-by-turn navigation to a selected spot.

For active priorities and feature designs, see [docs/roadmap.md](./docs/roadmap.md) and [docs/specs/](./docs/specs/_template.md). For engineering rules and Gitflow conventions, see [AGENTS.md](./AGENTS.md).

## Current Implementation (`v1.1.4+13`)
- **App Entry & Telemetry (`lib/main.dart`):** Initializes Firebase (`bikespot-nyc`), wires `FirebaseCrashlytics` for fatal Flutter and platform dispatcher errors, registers `ApiService` via `provider`, and renders a platform-adaptive shell (`CupertinoApp` on iOS, `MaterialApp` on Android).
- **Interactive Map (`lib/parking_map_screen.dart`, `lib/adaptive_fab.dart`):** Renders NYC bike parking using `mapbox_maps_flutter` (`GeoJsonSource` `"spots"` with `cluster: true`, `spots-cluster` and `spots-singles` circle layers, `spots-count` symbol layer, and tap interactions) alongside live location updates from `geolocator`.
- **Cloud Sync & Local Cache (`lib/api_service.dart`):** Downloads `/files/bike_spots.geojson` from `firebase_storage`, checks `metadata.updated` against `SharedPreferences` (`last_updated_timestamp`), and writes the GeoJSON file to `getApplicationSupportDirectory()`. `assets/spots.geojson` is also bundled in `pubspec.yaml`.
- **Spot Details & Directions (`lib/parking_spot.dart`, `lib/rack_type.dart`, `lib/parking_spot_details.dart`, `lib/adaptive_details_body.dart`):** Parses GeoJSON properties (`site_id`, `borough`, `racktype`, coordinates), maps 9 named `RackType` variants plus `other` to local rack imagery under `assets/images/racks/`, logs `firebase_analytics` events (`parking_details`, `navigation`), and hands off directions via `map_launcher` / `url_launcher`.

## Target Modular Layout (For Parallel Feature Development)
New features and refactors should move away from the flat `lib/` structure into isolated modules so concurrent worktrees avoid conflicts:
```text
lib/
├── core/                  # AnalyticsService, Firebase/storage sync, theme, shared models
├── features/
│   ├── map/               # Map view, clustering layers, location FAB
│   ├── spot_details/      # Spot detail sheet/screen & external map launcher
│   └── <new_feature>/     # Isolated feature slices (search, filters, saved spots, etc.)
└── main.dart
```
