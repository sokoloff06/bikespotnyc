# BikeSpotNYC Project Instructions

## 1. App Identity
- **App Name:** BikeSpotNYC ("NYC Bicycle Parking")
- **Framework & SDK:** Flutter `>=3.47.7`, Dart `>=3.11.0 <4.0.0` (`pubspec.yaml` version `1.1.4+13`)
- **Bundle / Application ID:** `com.visokolov.bikespotnyc` (iOS & Android)
- **Firebase Project:** `bikespot-nyc` (`firebase.json`)

## 2. Current Codebase Architecture
- `lib/main.dart`: Initializes `Firebase` (`DefaultFirebaseOptions.currentPlatform`) and `FirebaseCrashlytics` (`FlutterError.onError` and `PlatformDispatcher.instance.onError`), provides `ApiService` via `provider`, and mounts `CupertinoApp` on iOS or `MaterialApp` on Android.
- `lib/parking_map_screen.dart` & `lib/adaptive_fab.dart`: Interactive NYC map built on `mapbox_maps_flutter` (`GeoJsonSource` `"spots"` with `cluster: true`, layers `spots-cluster`, `spots-count`, `spots-singles`, and `TapInteraction` handlers `single-spot-tap` / `spots-cluster-tap`) plus `geolocator` live location tracking. App builds and local runs require `MAPBOX_ACCESS_TOKEN` passed via `--dart-define-from-file=api_keys.json`.
- `lib/api_service.dart`: Syncs `/files/bike_spots.geojson` from `firebase_storage`, compares `metadata.updated` against `SharedPreferences` (`last_updated_timestamp`), and caches `bike_spots.geojson` under `getApplicationSupportDirectory()`. (`assets/spots.geojson` is also bundled in `pubspec.yaml` and available for offline fallback; `clearLocalData()` currently clears legacy `sqflite` `parking_spots.db` on startup.)
- `lib/parking_spot.dart`, `lib/rack_type.dart`, `lib/parking_spot_details.dart`, `lib/adaptive_details_body.dart`: Parses NYC rack fields (`site_id`, `borough`, `racktype`, coordinates), maps 9 named `RackType` variants + `other` to photos under `assets/images/racks/`, and opens external turn-by-turn directions (`map_launcher` Apple/Google/Waze sheet on iOS; `geo:` URI via `url_launcher` with `map_launcher` fallback on Android).

## 3. Current `firebase_analytics` Events
Defined in `lib/parking_spot_details.dart`:
- `parking_details` (`borough`, `site_id`) — currently logged inside `ParkingSpotDetails.build()`. **Known issue:** widget rebuilds can overcount views; move into a dedicated `AnalyticsService` / screen-entry lifecycle (`initState` or route observer) during refactoring.
- `navigation` (`borough`, `site_id`) — logged when the user taps Navigate in `_showMapSelection`.

Any feature adding user interactions must document new events and parameters in its spec under `docs/specs/` and emit them through a centralized analytics wrapper once introduced.

## 4. Multi-Agent Structure & Conventions
- `AGENTS.md`: Engineering, architecture, and Gitflow source of truth (this file).
- `docs/roadmap.md`: Prioritized product & growth roadmap (`Now` / `Next` / `Later`) backed by GA4, Google Ads, App Store / Play Console reviews, and Crashlytics / Play Vitals evidence.
- `docs/specs/<feature-slug>.md`: Self-contained implementation contract (copied from `docs/specs/_template.md`) for parallel feature development.
- `.agents/agents/` & `.agents/skills/`: Specialist agents (`product-strategist`, `growth-analyst`) and operational playbooks (`bikespot-growth`, `bikespot-ads-ops`).

### Parallel Development Rules
- **Avoid merge collisions in `lib/parking_map_screen.dart`:** Do not run multiple concurrent feature branches that heavily edit `lib/parking_map_screen.dart`. Extract new capabilities into `lib/features/<feature>/` and shared services into `lib/core/` (such as `lib/core/analytics_service.dart`) so parallel worktrees touch isolated directories.
- **Tech debt note:** Remove the redundant legacy `lib/blueprint.md` in the next code PR that bumps the `pubspec.yaml` build number.
- **Flutter quality & safety:** Keep UI responsive across iOS (`Cupertino`) and Android (`Material`), guard async `setState` / `Navigator` / `ScaffoldMessenger` calls with `mounted` / `context.mounted`, maintain accessibility tap targets (`>=48x48` dp Android, `>=44x44` pt iOS) and semantic labels, and avoid expensive I/O inside `build()`.

## 5. Verification & Secret Hygiene
- Run `flutter analyze` and `flutter test` inside your worktree before merging any code change.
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
- **CI Deploy Warning (`master`):** This repository's production branch is `master` (not `main`). Pushing changes touching `android/**`, `lib/**`, `.github/**`, or `pubspec.yaml` to `master` triggers `.github/workflows/android_build.yml`, which builds a signed `.aab` and uploads a draft release to Google Play's `internal` track. Only promote code changes from `develop` to `master` when bumping `version` (`+N`) in `pubspec.yaml` for a release or when explicitly approved by the user.
