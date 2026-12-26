# BikeSpotNYC ("NYC Bicycle Parking")

Cross-platform Flutter mobile app (`com.visokolov.bikespotnyc`, `v1.4.0+22`) that helps New York City cyclists find public bicycle parking racks and corrals on an interactive map and launch turn-by-turn directions in one tap.

## Features

- **38,310 NYC DOT Bike Racks & Corrals + 1,433 Secure & Covered Locations:** Interactive Mapbox map (`mapbox_maps_flutter`) with real-time clustering (`spots-cluster`, `spots-count`, `spots-singles`) plus a violet **Secure & Covered** overlay (Oonee pods, DOT shelters, Local Law 51 garages).
- **Instant Offline-First Cold Start & Daily Sync:** Seeds local storage atomically (`.seed.tmp`) from bundled `assets/spots.geojson` and `assets/secure_spots.geojson` on first launch with zero network blocking—working reliably in subway dead zones and Airplane Mode—while checking Firebase Storage (`/files/bike_spots.geojson` and `/files/secure_parking.geojson`) on cold start and warm resume (`>= 6h` interval) via `.download.tmp` atomic rename.
- **Rack Details & Photos:** Displays borough, site ID, rack type (`Large Hoop`, `Small Hoop`, `U-Rack`, `Wave Rack`, `Bike Corral`, `Sled`, `Opal`, `Byrne`, `Staple`, `Other`), and rack reference imagery under `assets/images/racks/`.
- **1-Tap Turn-by-Turn Navigation:** Launches Apple Maps, Google Maps, or Waze on iOS (`CupertinoActionSheet` via `map_launcher`), and `geo:` navigation intents (with `map_launcher` fallback) on Android.
- **Platform-Adaptive & Accessible UI:** Native `CupertinoApp` on iOS and Material 3 `MaterialApp` on Android (light & dark themes), high-contrast primary palette (`#0056B3`), WCAG AA tap targets (`>=44x44` pt iOS / `>=48x48` dp Android), `Semantics` labels/headers/live regions, and `2.0x` dynamic text-scale support.
- **Telemetry, Remote Config & Attribution:** Firebase Crashlytics error reporting, centralized `RemoteConfigService` (`remoteconfig.template.json` orthogonal experiments for review prompt & iOS ATT timing), multi-sink `AnalyticsService` with GA4 cohort user properties (`rc_review_variant`, `rc_att_variant`), and iOS On-Device Measurement (`GoogleAdsOnDeviceConversion`).

## Tech Stack & App Identity

- **Application / Bundle ID:** `com.visokolov.bikespotnyc`
- **Version:** `1.4.0+20` (`pubspec.yaml`)
- **Framework & SDK:** Flutter `>=3.47.7`, Dart `>=3.11.0 <4.0.0`
- **Firebase Project:** `bikespot-nyc` (`firebase.json`)
- **iOS Native Dependencies:** Swift Package Manager (`ios/Runner.xcodeproj`, deployment target `15.6`)

## Architecture

```text
lib/
├── main.dart                                  # Firebase/Crashlytics init, MultiProvider, adaptive app shell
├── firebase_options.dart                      # FlutterFire platform configuration
├── core/
│   ├── analytics/analytics_service.dart       # Multi-sink AnalyticsService + FirebaseAnalyticsSink
│   ├── data/spots_repository.dart             # Offline-first GeoJSON seeding & Firebase Storage atomic sync
│   └── models/
│       ├── parking_spot.dart                  # GeoJSON feature property parser
│       └── rack_type.dart                     # RackType enum & asset path mapping
└── features/
    ├── map/
    │   ├── parking_map_screen.dart            # Mapbox cluster map, Geolocator tracking, tap navigation
    │   └── widgets/adaptive_fab.dart          # Accessible Cupertino/Material location FAB
    └── spot_details/
        ├── parking_spot_details.dart          # Rack details route & external directions launcher
        └── widgets/adaptive_details_body.dart # Scrollable, accessible rack detail layout

test/
├── core/analytics_service_test.dart           # Model parsing, multi-sink dispatch & tap-only logging tests
├── core/spots_repository_test.dart            # Offline seeding, atomic background sync & legacy DB cleanup tests
└── features/spot_details/parking_spot_details_a11y_test.dart  # WCAG AA tap target, contrast & text-scale tests
```

## Local Development Setup

### Prerequisites
- Flutter `>=3.47.7` and Dart `>=3.11.0`
- Android Studio / Android SDK (for Android builds)
- Xcode `>=16` / `26.x` on macOS (for iOS SwiftPM builds)
- `flutterfire_cli` activated (`dart pub global activate flutterfire_cli`) for iOS Crashlytics symbol script phases

### Required Gitignored Configuration Files
These files contain environment-specific keys and are intentionally excluded from Git (see `.gitignore`—never commit secrets):
1. `api_keys.json` at the repository root containing `MAPBOX_ACCESS_TOKEN`:
   ```json
   {
     "MAPBOX_ACCESS_TOKEN": "<your-mapbox-public-token>"
   }
   ```
2. `android/app/google-services.json` (Firebase Android config)
3. `ios/Runner/GoogleService-Info.plist` (Firebase iOS config)

### Install & Run
```sh
flutter pub get
flutter run --dart-define-from-file=api_keys.json
```

### Static Analysis & Tests
```sh
flutter analyze
flutter test
```
The automated test suite covers `114` unit, widget, and accessibility tests across `test/core/` and `test/features/`.

## Release & CI/CD

See **[docs/release-flow.md](./docs/release-flow.md)** for the full step-by-step release runbook.

1. **`develop -> master`:** Pre-stage `pubspec.yaml` (`X.Y.Z+N`), `distribution/whatsnew/whatsnew-en-US` (`<=500` chars), `distribution/play_release.json`, and `distribution/ios_release.json` on `develop`, run `flutter analyze` and `flutter test`, then merge `--no-ff` to `master`.
2. **`internal track`:**
   - **Android ([.github/workflows/android_build.yml](./.github/workflows/android_build.yml)):** Runs `flutter analyze`, `flutter test`, builds a signed `.aab`, reads `releaseName` from `pubspec.yaml`, and publishes (`status: completed`) to Google Play's `internal` track with `distribution/whatsnew/whatsnew-en-US`.
   - **iOS ([.github/workflows/ios_build.yml](./.github/workflows/ios_build.yml)):** Runs `flutter analyze`, `flutter test`, activates `flutterfire_cli`, archives `--no-codesign`, strips unbound Google XCFramework signatures, and Cloud-Signs/uploads to TestFlight (`ITSAppUsesNonExemptEncryption = false` for 1-click internal testing). See [docs/specs/ios-odm-linker.md](./docs/specs/ios-odm-linker.md) for Xcode linker guardrails.
3. **`store info`:** Run [`.github/workflows/ios_appstore_release.yml`](./.github/workflows/ios_appstore_release.yml) via `workflow_dispatch` on `master` with `mode=prepare_only` to populate TestFlight `"What to Test"`, App Store listing/`whatsNew`, build attachment, review notes, and age-rating declarations without submitting (and optionally `play_promote_production.yml` with `track=internal` for Play note updates).
4. **`testing`:** Validate both internal/TestFlight builds before promoting.
5. **`promote` (separate `workflow_dispatch` CI run, zero new commits/merges):**
   - **Android ([.github/workflows/play_promote_production.yml](./.github/workflows/play_promote_production.yml)):** Run via `workflow_dispatch` (`track=production`) on `master` to promote the already-uploaded `internal` bundle to `production` via [scripts/promote_play_production.py](./scripts/promote_play_production.py).
   - **iOS ([.github/workflows/ios_appstore_release.yml](./.github/workflows/ios_appstore_release.yml)):** Run via `workflow_dispatch` (`mode=submit_for_review`) on `master` to submit the tested TestFlight build to Apple App Store Review via [scripts/submit_ios_production.py](./scripts/submit_ios_production.py).

## Further Documentation

- [Canonical 5-Stage Release Flow](./docs/release-flow.md)
- [Architecture Blueprint](./blueprint.md)
- [Engineering & Gitflow Guide](./AGENTS.md)
- [Product & Growth Roadmap](./docs/roadmap.md)
- [Feature Specifications](./docs/specs/_template.md)
