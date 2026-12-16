# BikeSpotNYC ("NYC Bicycle Parking")

Cross-platform Flutter mobile app (`com.visokolov.bikespotnyc`, `v1.2.0+16`) that helps New York City cyclists find public bicycle parking racks and corrals on an interactive map and launch turn-by-turn directions in one tap.

## Features

- **36,812 NYC DOT Bike Racks & Corrals:** Interactive Mapbox map (`mapbox_maps_flutter`) with real-time clustering (`spots-cluster`, `spots-count`, `spots-singles`) and tap interactions.
- **Instant Offline-First Cold Start:** Seeds local storage atomically (`.seed.tmp`) from bundled `assets/spots.geojson` on first launch with zero network blocking—working reliably in subway dead zones and Airplane Mode—while syncing updates from Firebase Storage (`/files/bike_spots.geojson`) silently in the background via `.download.tmp` atomic rename.
- **Rack Details & Photos:** Displays borough, site ID, rack type (`Large Hoop`, `Small Hoop`, `U-Rack`, `Wave Rack`, `Bike Corral`, `Sled`, `Opal`, `Byrne`, `Staple`, `Other`), and rack reference imagery under `assets/images/racks/`.
- **1-Tap Turn-by-Turn Navigation:** Launches Apple Maps, Google Maps, or Waze on iOS (`CupertinoActionSheet` via `map_launcher`), and `geo:` navigation intents (with `map_launcher` fallback) on Android.
- **Platform-Adaptive & Accessible UI:** Native `CupertinoApp` on iOS and Material 3 `MaterialApp` on Android (light & dark themes), high-contrast primary palette (`#0056B3`), WCAG AA tap targets (`>=44x44` pt iOS / `>=48x48` dp Android), `Semantics` labels/headers/live regions, and `2.0x` dynamic text-scale support.
- **Telemetry & Attribution:** Firebase Crashlytics error reporting, centralized multi-sink `AnalyticsService` (`parking_details` on tap, `navigation` on directions launch), and iOS On-Device Measurement (`GoogleAdsOnDeviceConversion`).

## Tech Stack & App Identity

- **Application / Bundle ID:** `com.visokolov.bikespotnyc`
- **Version:** `1.2.0+16` (`pubspec.yaml`)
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
The automated test suite covers `25` unit, widget, and accessibility tests across `test/core/` and `test/features/`.

## Release & CI/CD

- **Gitflow:** Feature and fix branches (`feature/*`, `fix/*`) target `develop`; production releases promote `develop` to `master`.
- **Android CI/CD ([.github/workflows/android_build.yml](./.github/workflows/android_build.yml)):**
  - Pull requests and pushes to `master` touching `android/**`, `lib/**`, `.github/workflows/android_build.yml`, or `pubspec.yaml` run `flutter pub get`, `flutter analyze`, `flutter test`, and build a signed release `.aab`.
  - Pushes to `master` automatically publish the signed `.aab` (`status: completed`) to Google Play's `internal` testing track via `r0adkll/upload-google-play@v1` (using `distribution/whatsnew/whatsnew-en-US`).
  - **Zero-Rebuild Production Promotion ([.github/workflows/play_promote_production.yml](./.github/workflows/play_promote_production.yml)):** Updates `distribution/play_release.json` or runs [scripts/promote_play_production.py](./scripts/promote_play_production.py) on `ubuntu-latest` to promote an already-uploaded `internal` bundle directly to `production` via the Google Play Developer Publishing API without rebuilding the `.aab`.
- **iOS CI/CD ([.github/workflows/ios_build.yml](./.github/workflows/ios_build.yml)):**
  - Built via Swift Package Manager (`Runner.xcodeproj` / `Runner.xcworkspace`) with `ITSAppUsesNonExemptEncryption = false` in `ios/Runner/Info.plist` for zero-click TestFlight distribution.
  - Pull requests and pushes to `master` touching `ios/**`, `lib/**`, `.github/workflows/ios_build.yml`, or `pubspec.yaml` (plus manual `workflow_dispatch`) run `flutter analyze`, `flutter test`, activate `flutterfire_cli`, and build an unsigned release `.xcarchive` via `flutter build ipa --release --no-codesign`.
  - Pushes to `master` (and `workflow_dispatch`) export and upload directly to App Store Connect (`6753570808`) / TestFlight via Xcode Cloud Signing (`ios/Runner/ExportOptions.plist`), using GitHub Secrets `GOOGLE_SERVICE_INFO_PLIST_BASE64`, `APP_STORE_CONNECT_API_KEY_P8`, `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, and `API_KEYS_JSON_BASE64`. See [docs/specs/ios-odm-linker.md](./docs/specs/ios-odm-linker.md) for Xcode linker and On-Device Measurement guardrails.
  - **Zero-Rebuild App Store Submission ([.github/workflows/ios_appstore_release.yml](./.github/workflows/ios_appstore_release.yml)):** Updates `distribution/ios_release.json` or runs [scripts/submit_ios_production.py](./scripts/submit_ios_production.py) on `ubuntu-latest` to attach a tested TestFlight build, populate `whatsNew` / review metadata / age rating declarations, and submit to Apple App Store Review via the App Store Connect API without rebuilding the `.ipa`.

## Further Documentation

- [Architecture Blueprint](./blueprint.md)
- [Engineering & Gitflow Guide](./AGENTS.md)
- [Product & Growth Roadmap](./docs/roadmap.md)
- [Feature Specifications](./docs/specs/_template.md)
