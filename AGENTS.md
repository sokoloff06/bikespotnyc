# BikeSpotNYC Project Instructions

## 1. App Identity
- **App Name:** BikeSpotNYC ("NYC Bicycle Parking")
- **Framework & SDK:** Flutter `>=3.47.7`, Dart `>=3.11.0 <4.0.0` (`pubspec.yaml` version `1.2.0+14`)
- **Bundle / Application ID:** `com.visokolov.bikespotnyc` (iOS & Android)
- **Firebase Project:** `bikespot-nyc` (`firebase.json`)

## 2. Current Codebase Architecture
- `lib/main.dart`: Initializes `Firebase` (`DefaultFirebaseOptions.currentPlatform`) and `FirebaseCrashlytics` (`FlutterError.onError` and `PlatformDispatcher.instance.onError`), provides `AnalyticsService` (defaulting to `[FirebaseAnalyticsSink()]`) and `SpotsRepository` via `MultiProvider` (`provider`), and mounts `CupertinoApp` on iOS (`buildCupertinoTheme()`) or `MaterialApp` on Android (`buildMaterialTheme(Brightness.light/dark)`) using accessible high-contrast primary brand color `MyApp.primaryColor = Color(0xFF0056B3)`.
- `lib/core/analytics/analytics_service.dart`: Multi-sink analytics facade (`AnalyticsSink`, `FirebaseAnalyticsSink`, `AnalyticsService`) with per-sink sync/async error isolation (`logParkingDetailsViewed`, `logNavigationStarted`), designed so `P2.9` `AppsFlyerAnalyticsSink` attaches without modifying UI files.
- `lib/core/data/spots_repository.dart`: Offline-first GeoJSON repository — `getInitialGeoJsonUri()` returns cached `${appSupportDir}/bike_spots.geojson` immediately or atomically seeds from bundled `assets/spots.geojson` (`36,812` spots) via `.seed.tmp` with zero network calls; `syncRemoteSpotsInBackground()` checks `FirebaseStorage` `/files/bike_spots.geojson` `metadata.updated` against `SharedPreferences` `last_updated_timestamp`, downloads via `.download.tmp` atomic rename, and emits updated URIs on `onSpotsUpdated`; `_cleanupLegacyDatabase` performs one-time session cleanup of legacy `sqflite` `parking_spots.db`.
- `lib/core/models/parking_spot.dart` & `lib/core/models/rack_type.dart`: Parses NYC rack fields (`site_id`, `borough`, `racktype`, numeric/string coordinates) and maps 9 named `RackType` variants + `other` to photos under `assets/images/racks/`.
- `lib/features/map/parking_map_screen.dart` & `lib/features/map/widgets/adaptive_fab.dart`: Interactive NYC map on `mapbox_maps_flutter` (`MapboxOptions.setAccessToken` in `initState()`, `GeoJsonSource` `"spots"` with `cluster: true`, layers `spots-cluster`, `spots-count`, `spots-singles`, live `onSpotsUpdated` source refresh, `TapInteraction` handlers `single-spot-tap` / `spots-cluster-tap`, accessible `Semantics(liveRegion: true)` loading overlay, and `geolocator` live location tracking via accessible `AdaptiveFab`). App builds and local runs require `MAPBOX_ACCESS_TOKEN` passed via `--dart-define-from-file=api_keys.json`.
- `lib/features/spot_details/parking_spot_details.dart` & `lib/features/spot_details/widgets/adaptive_details_body.dart`: Scrollable (`SingleChildScrollView`), accessible rack detail view (`Semantics(header: true)` on `siteId`, fallback image semantics `'Rack photo unavailable'`, `>=44x44` pt iOS / `>=48x48` dp Android tap targets) opening external turn-by-turn directions (`map_launcher` Apple/Google/Waze sheet on iOS; `geo:` URI via `url_launcher` with `map_launcher` fallback on Android).

## 3. Current `firebase_analytics` Events
`FirebaseAnalytics.instance.logEvent` exists **only** inside `FirebaseAnalyticsSink` (`lib/core/analytics/analytics_service.dart`) and is never invoked inside any `Widget.build()` method:
- `parking_details` (`borough`, `site_id`, `rack_type`) — logged once per rack tap inside `ParkingMapScreen._navigateToDetails(ParkingSpot)` via `AnalyticsService.logParkingDetailsViewed`. *(Keep off GA4 Key Events until post-release `1.2.0` confirms 1:1 tap counts vs. legacy `build()` data.)*
- `navigation` (`borough`, `site_id`, `rack_type`) — logged once when the user taps Navigate in `ParkingSpotDetails._showMapSelection` via `AnalyticsService.logNavigationStarted` (GA4 Key Event `13260137438`).

Any feature adding user interactions must document new events and parameters in its spec under `docs/specs/` and emit them through `AnalyticsService` (`lib/core/analytics/analytics_service.dart`).

## 4. Multi-Agent Structure & Conventions
- `AGENTS.md`: Engineering, architecture, and Gitflow source of truth (this file).
- `docs/roadmap.md`: Prioritized product & growth roadmap (`Now` / `Next` / `Later`) backed by GA4, Google Ads, App Store / Play Console reviews, and Crashlytics / Play Vitals evidence.
- `docs/specs/<feature-slug>.md`: Self-contained implementation contract (copied from `docs/specs/_template.md`) for parallel feature development.
- `.agents/agents/` & `.agents/skills/`: Specialist agents (`product-strategist`, `growth-analyst`) and operational playbooks (`bikespot-growth`, `bikespot-ads-ops`).

### Parallel Development Rules
- **Avoid merge collisions in `lib/features/map/parking_map_screen.dart`:** Do not run multiple concurrent feature branches that heavily edit `lib/features/map/parking_map_screen.dart`. Extract new capabilities into `lib/features/<feature>/` and shared services into `lib/core/` (such as `lib/core/analytics/analytics_service.dart`) so parallel worktrees touch isolated directories.
- **Flutter quality & safety:** Keep UI responsive across iOS (`Cupertino`) and Android (`Material`), guard async `setState` / `Navigator` / `ScaffoldMessenger` calls with `mounted` / `context.mounted`, maintain accessibility tap targets (`>=48x48` dp Android, `>=44x44` pt iOS) and semantic labels, and avoid expensive I/O inside `build()`.

## 5. Verification, Automated Tests & Secret Hygiene
- Run `flutter analyze` and `flutter test` (`25/25` automated unit, widget, and accessibility tests) inside your worktree before merging any code change:
  - `test/core/analytics_service_test.dart` (`7` tests): `ParkingSpot.fromJson` string/numeric coordinate parsing; `AnalyticsService` multi-sink dispatch (`parking_details`, `navigation` with `borough`/`site_id`/`rack_type`), sync/async sink failure isolation, no-`onError` safety; `ParkingSpotDetails` Android & iOS widget rebuild tests (`0` `parking_details` across `4` rebuilds; `1` `navigation` on Navigate tap).
  - `test/core/spots_repository_test.dart` (`9` tests): offline cold-start atomic `.seed.tmp` seeding from `assets/spots.geojson` (`0` network calls); warm-start cached URI return; empty-file re-seed; skip download on matching `last_updated_timestamp`; atomic `.download.tmp` download + `onSpotsUpdated` emission when newer; preserve cached file & delete `.download.tmp` on `SocketException`; one-time legacy `parking_spots.db` cleanup; preserve timestamp when legacy DB absent; concurrent sync deduplication & post-`dispose` safety.
  - `test/features/spot_details/parking_spot_details_a11y_test.dart` (`9` tests): Android & iOS `ParkingSpotDetails` + `AdaptiveFab` light/dark WCAG checks (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`), `isHeader` semantics on `siteId`, missing rack photo fallback (`'Rack photo unavailable'`), `2.0x` text-scale zero-overflow at `320x480`, and pushed-route Back button tap target & contrast at `2.0x` text scale on Android & iOS.
- **iOS ODM Verification & `AdSupport` Guardrails (`Xcode 26.3` + `iOS 26.3.1` Universal Simulator + `flutterfire_cli 1.5.0`):** Build **ad-hoc signed** (`flutter build ios --simulator --debug --dart-define-from-file=api_keys.json`, omitting `--no-codesign` so Simulator Keychain entitlements do not fail with `-34018`), run `xcrun simctl uninstall booted com.visokolov.bikespotnyc` before install, launch with `-FIRDebugEnabled`, and capture OSLog with `--level debug` to verify `[I-ACS023278]` (`GoogleAdsOnDeviceConversion 3.8.0`), `_psmvalue_gads` (`[I-ACS023087]`), and `_fx` (`_fxs = psm_gads` HTTP `204`). Keep `AdSupport.framework` unlinked until `P2.9` adds `ATTrackingManager` + App Store Privacy `"Used for Tracking"` (Guideline `5.1.2`; `[I-ACS044002]` is expected and harmless to ODM), and **never** set `FIREBASE_ANALYTICS_WITHOUT_ADID=true` (strips `GoogleAdsOnDeviceConversion`).
- **Never** read, print, log, or stage secret or credential files: `api_keys.json`, `.env*`, `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, `github-play-deploy-service-account-key.json`, or `*.txt` keystore/API key files.

## 6. Repo-Specific Gitflow & CI Warning (`feature/* -> develop -> master`)
- **Branch & Worktree Isolation:** The primary checkout `/Users/homac/bikespotnyc` tracks `develop` (and holds local untracked assets such as `promo_videos/`). Never edit, commit, or switch branches inside `/Users/homac/bikespotnyc`. Perform all edits, tests, commits, and merges inside a dedicated worktree off `origin/develop`, e.g. `/tmp/bikespotnyc-wt-<slug>` on branch `feature/<slug>` or `fix/<slug>`.
- **Explicit Staging Only:** Always stage exact file paths (`git add path/to/file`). Never run `git add .`, `git add -A`, `git add -u`, or `git commit -a`.
- **Merging into `develop` from a Worktree:** Because the primary checkout keeps `develop` checked out, Git prevents checking out `develop` directly in another worktree. Merge using a detached `origin/develop` HEAD:
  ```sh
  git fetch origin
  git checkout --detach origin/develop
  git merge --no-ff feature/<slug> -m "Merge branch 'feature/<slug>' into develop"
  git push origin HEAD:develop
  ```
- **CI Deploy Warning (`master`):** This repository's production branch is `master` (not `main`). Pushing changes touching `android/**`, `lib/**`, `.github/workflows/android_build.yml`, or `pubspec.yaml` to `master` triggers `.github/workflows/android_build.yml` (`flutter analyze`, `flutter test`, signed `.aab` build, and `status: completed` publish to Google Play's `internal` track). Pushing changes touching `ios/**`, `lib/**`, `.github/workflows/ios_build.yml`, or `pubspec.yaml` to `master` triggers `.github/workflows/ios_build.yml` (`flutter analyze`, `flutter test`, Xcode archive, and Cloud-Signed TestFlight upload using `ios/Runner/ExportOptions.plist`). Only promote code changes from `develop` to `master` when bumping `version` (`+N`) in `pubspec.yaml` for a release or when explicitly approved by the user.
