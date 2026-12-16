# Feature Spec: Core Modularization, Multi-Sink Analytics & Instant Offline-First Cold Start

- **Slug:** `core-modularization-offline`
- **Roadmap IDs:** `DEV-P0-2` + `DEV-P0-3`
- **Owner / Strategist:** `product-strategist`
- **Status:** `Shipped in 1.2.0+14 (lib/blueprint.md removed; Android published to Play internal track via CI; iOS ready for Xcode archive / TestFlight upload)`
- **Target Module(s):** `lib/core/analytics/`, `lib/core/data/`, `lib/core/models/`, `lib/features/map/`, `lib/features/spot_details/`, `lib/main.dart`, `test/`

---

## 1. Problem & Evidence
- **User & Engineering Problems:**
  1. **Flat `lib/` Merge Bottleneck (`DEV-P0-2`):** All Dart files sit directly under `lib/` (`parking_map_screen.dart` is `346` lines combining Mapbox rendering, GeoJSON loading, location tracking, and navigation). Concurrent feature branches (`DEV-P1-1`, `DEV-P2-1`, `DEV-P2-2`, `DEV-P2-3`, `P2.9`) cannot land cleanly without merge collisions. Additionally, `MapboxOptions.setAccessToken` is currently called inside `ParkingMapScreen.build()` (`lib/parking_map_screen.dart:148`).
  2. **`parking_details` Overcounting Bug (`DEV-P0-2`):** `FirebaseAnalytics.instance.logEvent(name: 'parking_details', ...)` currently executes inside `ParkingSpotDetails.build()` (`lib/parking_spot_details.dart:105-111`), re-firing on every rebuild (e.g., opening/closing `CupertinoActionSheet`, rotation, theme changes) and inflating counts.
  3. **No Multi-Sink Analytics Facade (`DEV-P0-2` + `P2.9` prep):** Analytics calls are hardcoded directly to `FirebaseAnalytics.instance`, preventing unit testing without Firebase channel mocks and blocking clean `P2.9` AppsFlyer sink attachment.
  4. **Network-Blocked Cold Start (`DEV-P0-3`):** `ParkingMapScreen.loadMarkers()` (`lib/parking_map_screen.dart:180-189`) awaits `_apiService.getGeoJsonUri()` -> `_initializeAndCacheSpots()` (`lib/api_service.dart:10-42`) behind a full-screen `ModalBarrier` spinner while downloading `/files/bike_spots.geojson` (`~25.4 MB`) from `FirebaseStorage` — ignoring the `36,812` spots already bundled in `assets/spots.geojson` (`pubspec.yaml:80`), writing directly to `bike_spots.geojson` (non-atomic), and calling `clearLocalData()` unawaited on every launch.
- **Evidence (Refreshed `2026-12-16`):**
  - **Overcounting in GA4 (`properties/507306449`):** iOS recorded `2,045` `parking_details` events across `201` users (`10.2` events/user) vs. `131` `navigation` events across `59` users, forcing `parking_details` to remain off GA4 Key Events until moved out of `build()`.
  - **Android Cold-Start & Retention Gap:** Android 30d engaged session rate dropped to **`37.8%`** (`64.7%` all-time) with **`53.0%` (`149/281`) `app_remove`**, compared to iOS **`84.2%`** (`88.8%` 30d) engaged sessions. Eliminating the blocking network download on startup directly removes blank/spinner abandonment in NYC subway dead zones and first-time launches.

---

## 2. User Experience & Acceptance Criteria
- **Happy Path:**
  1. **Instant Cold Start (`DEV-P0-3`):** On app open, `SpotsRepository.getInitialGeoJsonUri()` immediately returns the URI of `${appSupportDir}/bike_spots.geojson` if present and non-empty. If absent (first-ever install or cleared storage), it atomically copies bundled `assets/spots.geojson` (`36,812` spots) via `${appSupportDir}/bike_spots.geojson.tmp` -> atomic rename to `bike_spots.geojson` with **zero network calls**.
  2. **Immediate Map Render:** `ParkingMapScreen` adds the Mapbox `"spots"` `GeoJsonSource` and layers immediately from local storage (`_isLoading` never awaits `FirebaseStorage`).
  3. **Silent Background Sync & Live Refresh:** `SpotsRepository.syncInBackground()` asynchronously checks `FirebaseStorage.instance.ref('/files').child('bike_spots.geojson').getMetadata()`, compares `metadata.updated.toIso8601String()` against `SharedPreferences` `last_updated_timestamp`, and only if newer writes to `bike_spots.geojson.tmp`, verifies non-empty write, atomically renames to `bike_spots.geojson`, saves `last_updated_timestamp`, and emits the updated URI on `onSpotsUpdated`. `ParkingMapScreen` listens to `onSpotsUpdated` (guarded by `mounted`) and updates the `"spots"` `GeoJsonSource` seamlessly.
  4. **One-Time Legacy SQLite Cleanup:** `clearLegacyDatabaseIfNeeded()` deletes legacy `${docsDir}/parking_spots.db` safely at most once (persisted via a `SharedPreferences` marker such as `legacy_sqlite_cleaned_v1`), without deleting `last_updated_timestamp` when `bike_spots.geojson` is already seeded.
  5. **Accurate Tap & Navigation Tracking (`DEV-P0-2`):** Tapping a single rack marker (`single-spot-tap`) triggers `AnalyticsService.logParkingDetailsViewed(spot)` **once per tap** inside `_navigateToDetails(ParkingSpot)` before pushing `ParkingSpotDetails` (`build()` emits zero events). Tapping Navigate inside `AdaptiveDetailsBody` invokes `AnalyticsService.logNavigationStarted(spot)` once inside `_showMapSelection`.
- **Platform Behavior:**
  - **iOS (`Cupertino`):** Preserves `CupertinoApp`, `CupertinoPageScaffold` / `CupertinoNavigationBar`, `CupertinoButton.filled` (Navigate CTA), `CupertinoActionSheet` (`MapApp.apple`, `MapApp.google`, `MapApp.waze`), and `AdaptiveFab` (`CupertinoIcons.location_fill`).
  - **Android (`Material`):** Preserves `MaterialApp`, Material 3 `Scaffold` / `AppBar`, `FloatingActionButton` (`Icons.my_location`), `ElevatedButton` (Navigate CTA), `geo:` intent via `url_launcher` with `MapLauncher.marker` fallback, and `SnackBar` on launch error.
- **Edge Cases & Offline Behavior:**
  - **First Launch Offline (Airplane Mode / Subway):** Map renders all `36,812` spots from bundled `assets/spots.geojson` in milliseconds; background `FirebaseStorage` sync fails silently (caught + logged in debug/non-fatal without disturbing UI or overwriting `bike_spots.geojson`).
  - **Corrupted or Interrupted Remote Download:** If `writeToFile` fails mid-transfer, `.tmp` is deleted in `finally`, existing `bike_spots.geojson` and `last_updated_timestamp` remain untouched.
  - **Widget Rebuilds:** Rotating the screen, opening/dismissing `CupertinoActionSheet`, or parent rebuilds of `ParkingSpotDetails` trigger **0** `parking_details` analytics events; `MapboxOptions.setAccessToken` runs in `initState()` (not `build()`).
  - **Widget Lifecycle Guards:** All async callbacks in `ParkingMapScreen` / `ParkingSpotDetails` guard `setState`, `Navigator`, `ScaffoldMessenger`, and Mapbox calls with `mounted` / `context.mounted` and cancel stream subscriptions in `dispose()`.
- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - **Tap Targets:** Enforce `>=48x48` dp on Android and `>=44x44` pt on iOS for `AdaptiveFab` (currently iOS `CupertinoButton` uses `padding: const EdgeInsets.all(8.0)` around a `24pt` icon = `40x40` pt — wrap/constrain to `minSize: 44.0` / `ConstrainedBox(minWidth: 44, minHeight: 44)`) and the Navigate button.
  - **Semantics:** Add `Semantics` labels/hints to `AdaptiveFab` (`"Center map on current location"`), rack detail image (`Semantics(label: '${parkingSpot.rackType.displayName} bicycle rack', image: true)`), and Navigate CTA (`"Navigate to ${parkingSpot.siteId}"` / `"Open turn-by-turn directions"`).
  - **Text Scaling & Contrast:** Wrap `AdaptiveDetailsBody` content in `SingleChildScrollView` so `200%+` dynamic text scaling does not clip or overflow; maintain `>=4.5:1` contrast across iOS & Android themes.

---

## 3. Architecture & File Boundaries
> **Note for `P2.9` Coordination:** `lib/core/analytics/analytics_service.dart` is the canonical path introduced here (superseding the pre-modularization shorthand `lib/core/analytics_service.dart` noted in earlier drafts of `appsflyer-attribution.md`).

- **Create:**
  - `lib/core/models/parking_spot.dart` (relocated from `lib/parking_spot.dart`)
  - `lib/core/models/rack_type.dart` (relocated from `lib/rack_type.dart`)
  - `lib/core/analytics/analytics_service.dart`:
    - `abstract interface class AnalyticsSink` (`Future<void> logEvent(String name, Map<String, Object> parameters)`)
    - `class FirebaseAnalyticsSink implements AnalyticsSink`
    - `class AnalyticsService` holding `List<AnalyticsSink>` (swappable/extensible for `P2.9` `AppsFlyerAnalyticsSink` without UI edits), exposing `logParkingDetailsViewed(ParkingSpot spot)` and `logNavigationStarted(ParkingSpot spot)` with `try/catch` fault isolation per sink.
  - `lib/core/data/spots_repository.dart`:
    - `getInitialGeoJsonUri()` (existing file or atomic `.tmp` seed from `assets/spots.geojson`)
    - `syncInBackground()` (`FirebaseStorage` metadata check -> `.tmp` download -> atomic rename -> `SharedPreferences` `last_updated_timestamp` -> emits on `onSpotsUpdated`)
    - `Stream<String> get onSpotsUpdated`
    - `clearLegacyDatabaseIfNeeded()` (one-time safe `parking_spots.db` cleanup)
  - `lib/features/map/parking_map_screen.dart` (relocated + uses `SpotsRepository`, `AnalyticsService`, `initState` token setup, `onSpotsUpdated` live refresh)
  - `lib/features/map/widgets/adaptive_fab.dart` (relocated + `>=44x44` pt iOS / `>=48x48` dp Android + `Semantics`)
  - `lib/features/spot_details/parking_spot_details.dart` (relocated + zero `build()` analytics + receives `AnalyticsService`)
  - `lib/features/spot_details/widgets/adaptive_details_body.dart` (relocated + `SingleChildScrollView` + `Semantics`)
  - `test/core/analytics_service_test.dart` (`7` tests)
  - `test/core/spots_repository_test.dart` (`9` tests)
  - `test/features/spot_details/parking_spot_details_a11y_test.dart` (`9` tests)
- **Modify:**
  - `lib/main.dart` (wire `SpotsRepository` and `AnalyticsService([FirebaseAnalyticsSink()])` via `provider` and mount `features/map/parking_map_screen.dart`)
  - Remove superseded flat files once all imports point to `lib/core/**` and `lib/features/**`: `lib/api_service.dart`, `lib/parking_map_screen.dart`, `lib/parking_spot.dart`, `lib/rack_type.dart`, `lib/parking_spot_details.dart`, `lib/adaptive_details_body.dart`, `lib/adaptive_fab.dart` *(ensure zero stray imports remain)*.
- **Do Not Touch (Conflict Guard):**
  - **Keep `pubspec.yaml` at `version: 1.1.4+13`** and **leave `lib/blueprint.md` untouched** during Wave 1 (per resolved decision: a separate release agent handles version bumps and `lib/blueprint.md` cleanup).
  - Do not touch `ios/Runner.xcodeproj/project.pbxproj` (reserved for `DEV-P0-1`).
  - Do not add `P1` review prompt (`lib/features/review_prompt/`), `P2.1` extra street metadata parsing, or `P2.9` AppsFlyer SDK inside this PR.

---

## 4. Analytics & Conversion Events
`FirebaseAnalytics.instance.logEvent` must exist **only** inside `FirebaseAnalyticsSink` (`lib/core/analytics/analytics_service.dart`), never inside any `Widget.build()` method.

| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event / Ads Conversion? |
| :--- | :--- | :--- | :--- |
| `parking_details` | Once per tap inside `_navigateToDetails(ParkingSpot)` via `AnalyticsService.logParkingDetailsViewed` | `borough`, `site_id`, `rack_type` | No *(keep off Key Events until post-release audit confirms clean 1:1 tap counts)* |
| `navigation` | Once per Navigate tap inside `_showMapSelection` via `AnalyticsService.logNavigationStarted` | `borough`, `site_id`, `rack_type` | Yes — GA4 Key Event (`13260137438`) |

---

## 5. Verification Plan
- [x] `flutter analyze` passes with zero errors or warnings; `grep -rn "logEvent" lib/` matches only `lib/core/analytics/analytics_service.dart`.
- [x] `flutter test` passes (`25/25` tests across `3` files), covering:
  - `test/core/analytics_service_test.dart` (`7` tests): `ParkingSpot.fromJson` coordinate parsing, `AnalyticsService` multi-sink dispatch (`parking_details`, `navigation` with `borough`, `site_id`, `rack_type`) and sync/async sink fault isolation, plus `ParkingSpotDetails` Android & iOS widget rebuild tests (`0` `parking_details` across `4` rebuilds; `1` `navigation` on Navigate tap).
  - `test/core/spots_repository_test.dart` (`9` tests): (1) returns existing `${appSupportDir}/bike_spots.geojson` immediately without network; (2) atomically seeds from `assets/spots.geojson` via `.seed.tmp` rename when missing or empty; (3) downloads remote updates to `.download.tmp`, updates `last_updated_timestamp`, and emits on `onSpotsUpdated`; (4) preserves cached file & timestamp on `SocketException` failure; (5) executes one-time `parking_spots.db` cleanup safely; (6) deduplicates concurrent syncs and handles `dispose()`.
  - `test/features/spot_details/parking_spot_details_a11y_test.dart` (`9` tests): accessibility guideline checks (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`) across light & dark themes, semantic header on `siteId`, fallback `'Rack photo unavailable'` image semantics, `2.0x` text scaling (`320x480` zero-overflow), and pushed-route Back button targets/contrast on `AdaptiveFab` and `ParkingSpotDetails` / `AdaptiveDetailsBody`.
- [x] Verified in `flutter_a11y_agent` review (follow-up contrast, dark-mode `CupertinoColors`, opaque iOS FAB, `liveRegion` loading overlay, and back-button semantics remediation merged in `bae5c2f`).
- [ ] Manual verification checklist:
  - Cold start on iOS Simulator & Android Emulator in **Airplane Mode** (fresh install) immediately renders `36,812` NYC bike spots with zero blocking network modal.
  - Re-enable network: background sync updates cache when remote timestamp differs without resetting camera position.
  - GA4 DebugView logs exactly **1** `parking_details` per rack tap (no extra events when opening `CupertinoActionSheet` or rotating) and **1** `navigation` with `rack_type` on Navigate tap.
