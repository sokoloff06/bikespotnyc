# Feature Spec: Map Gestures, Bike Corrals Highlighting & Spot Type Filter

- **Slug:** `map-gestures-corrals-filter`
- **Roadmap ID:** `DEV-P2-2` (`P2.2`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Implemented on develop (Wave 2)`
- **Target Module(s):** `lib/core/models/spot_filter.dart`, `lib/core/data/spots_repository.dart`, `lib/core/analytics/analytics_service.dart`, `lib/features/map/parking_map_screen.dart`, `lib/features/map/widgets/{spot_filter_bar,map_zoom_controls,map_status_banner,adaptive_fab}.dart`, `test/`

---

## 1. Problem & Evidence
- **User Problem:**
  1. **Disabled One-Handed Map Ergonomics:** `ParkingMapScreen.loadMarkers()` (`lib/features/map/parking_map_screen.dart:283-292`) disables `rotateEnabled`, `doubleTapToZoomInEnabled`, `doubleTouchToZoomOutEnabled`, `quickZoomEnabled`, and `pinchPanEnabled` in `GesturesSettings`, blocking standard one-handed zoom and map orientation when riders inspect blocks or walk to a rack.
  2. **Hidden High-Capacity Bike Corrals:** `spots-singles` (`lib/features/map/parking_map_screen.dart:268-280`) renders every single rack identically as a blue `8`-radius dot, hiding NYC DOT's **`837` Bike Corrals** (multi-rack in-street parking corrals preferred by e-bike, cargo bike, and group riders) among **`35,975` Sidewalk Racks**.
  3. **Undersized Tap Targets:** `single-spot-tap` is currently bound directly to `spots-singles` (`circleRadius: 8`, `16x16` logical px visual diameter), far below `>=44x44` pt iOS / `>=48x48` dp Android touch target guidelines.
- **Evidence (Refreshed `2026-12-16`):**
  - **Retention & Stickiness (`properties/507306449`):** `30d` stickiness is **`DAU/MAU 1.68%`** and **`WAU/MAU 8.37%`**. On Android, only **`14.2%`** (`40/281`) of new users reach `parking_details` (`37.8%` `30d` engaged session rate vs. `88.8%` on iOS). Removing map-gesture friction and enlarging single-spot touch targets directly eases pin discovery.
  - **Bundled GeoJSON Inventory (`assets/spots.geojson`, `36,812` total spots):** Contains **`837` Bike Corrals** (`program == 'Bike Corral'` / `racktype == 'Bike Corral'`) and **`35,975` Sidewalk Racks** (`13,895` Large Hoop, `13,613` Small Hoop, `6,842` U Rack, `1,196` Wave Rack, plus minor variants).

---

## 2. User Experience & Acceptance Criteria
- **Map Gestures Restored:**
  - In `ParkingMapScreen.loadMarkers()`, update `mapbox.GesturesSettings`:
    - `rotateEnabled: true`
    - `doubleTapToZoomInEnabled: true`
    - `doubleTouchToZoomOutEnabled: true`
    - `quickZoomEnabled: true`
    - `pinchPanEnabled: true`
    - `pitchEnabled: false` *(kept disabled per `2026-12-16` user approval to preserve predictable 2D street blocks)*
- **Data & Mapbox Clustering Design (`SpotFilter` + `SpotsRepository`):**
  - **Why Source-Level Filtering Is Required:** `mapbox_maps_flutter` `GeoJsonSource` does not expose a native source-level `filter` property, and placing a Mapbox layer-level `filter` on `spots-cluster` / `spots-count` / `spots-singles` breaks `cluster: true` `point_count` bubbles (clusters still aggregate unfiltered features from the `GeoJsonSource`, causing mismatched bubble counts or empty clusters).
  - **`SpotFilter` Enum (`lib/core/models/spot_filter.dart`):**
    - `SpotFilter.all` (`wireValue: 'all'`, pill label `'All'`, semantics label `'All bike parking spots'`)
    - `SpotFilter.corralsOnly` (`wireValue: 'corrals'`, pill label `'Bike Corrals'`, semantics label `'Bike Corrals only'`)
    - `SpotFilter.sidewalkRacksOnly` (`wireValue: 'racks'`, pill label `'Sidewalk Racks'`, semantics label `'Sidewalk Racks only'`)
    - **Corral Predicate:** A GeoJSON feature belongs to `corralsOnly` when `(props['program']?.toString().trim() == 'Bike Corral')` OR `(props['racktype']?.toString().toUpperCase().contains('CORRAL') ?? false)`; `sidewalkRacksOnly` matches the exact complement.
  - **`SpotsRepository.getGeoJsonUriForFilter(SpotFilter filter)` (`lib/core/data/spots_repository.dart`):**
    - `SpotFilter.all` delegates directly to `getInitialGeoJsonUri()` (`${supportDir}/bike_spots.geojson`).
    - `SpotFilter.corralsOnly` derives and caches `${supportDir}/bike_spots_corrals.geojson` (`837` features in bundled dataset).
    - `SpotFilter.sidewalkRacksOnly` derives and caches `${supportDir}/bike_spots_racks.geojson` (`35,975` features in bundled dataset).
    - **Cache Hit:** If the derived target file exists and `length > 0`, return its `file://` URI immediately with zero re-parsing.
    - **Off-Main-Thread Derivation & Atomic Write:** Ensure `${supportDir}/bike_spots.geojson` is seeded via `getInitialGeoJsonUri()`, filter the `FeatureCollection` inside a `compute()` isolate so UI rendering never stutters on the `~25.4 MB` GeoJSON, write to `${supportDir}/<target>.filter.tmp` (`flush: true`), and atomically `rename()` to the final target path (cleaning `.filter.tmp` on error).
    - **Cache Invalidation on Background Sync:** Whenever `syncRemoteSpotsInBackground()` applies a newer remote `bike_spots.geojson`, delete cached `bike_spots_corrals.geojson` and `bike_spots_racks.geojson` before emitting `onSpotsUpdated`.
  - **In-Place Source Update:** Switching filters calls `await map.setStyleSourceProperty('spots', 'data', uri)`, keeping Mapbox clustering, camera position/zoom/bearing, and layer bindings intact.
- **Distinct `spots-singles` Visual Styling & Native `TapInteraction` Touch Tolerance:**
  - **`spots-singles` (`CircleLayer`, `filter: ['!', ['has', 'point_count']]`):**
    - Use Mapbox style expressions matching `'Bike Corral'` (`['any', ['==', ['get', 'program'], 'Bike Corral'], ['==', ['get', 'racktype'], 'Bike Corral']]`):
      - **Bike Corrals:** calm sage-emerald fill **`#13795B`**, **`circleRadius: 10.5`** (`13.5` when selected), crisp white halo **`#FFFFFF`** (`circleStrokeWidth: 2.0`, `3.5` when selected).
      - **Sidewalk Racks:** calm brand blue fill **`#1E63B5`**, **`circleRadius: 7.5`** (`10.5` when selected), crisp white halo **`#FFFFFF`** (`circleStrokeWidth: 2.0`, `3.5` when selected).
  - **Direct Layer `TapInteraction` with `radius` Tolerance (No `0.0`-Opacity Hit Layers):**
    - Do **not** bind `TapInteraction` to `0.0`-opacity `CircleLayer`s (Mapbox GL Native skips render/query buckets when `circleOpacity == 0.0` and `circleStrokeOpacity == 0.0`).
    - Bind `TapInteraction` (`interactionID: 'spots-cluster-tap'`) directly to `FeaturesetDescriptor(layerId: 'spots-cluster')` with `radius: 8.0` Android / `6.0` iOS, zooming via `getGeoJsonClusterExpansionZoom` + `easeTo`.
    - Bind `TapInteraction` (`interactionID: 'single-spot-tap'`) directly to `FeaturesetDescriptor(layerId: 'spots-singles')` with `radius: 16.5` Android / `14.5` iOS (`>=44x44` pt iOS / `>=48x48` dp Android effective touch target), opening the inline `SpotDetailsSheet` (`_selectSpot`).
- **Happy Path & Platform Behavior (`SpotFilterBar`):**
  - Mount `SpotFilterBar` (`lib/features/map/widgets/spot_filter_bar.dart`) in a top `SafeArea(bottom: false)` inside `ParkingMapScreen`'s `Scaffold` body `Stack` (below the outer `_buildLoadingIndicator()` barrier).
  - Horizontal `SingleChildScrollView(scrollDirection: Axis.horizontal)` containing the 3 filter pills (**All**, **Bike Corrals**, **Sidewalk Racks**).
  - **iOS (`Cupertino`):** Tactile pill buttons (`CupertinoButton` / opaque pill container respecting `CupertinoTheme` & light/dark brightness) over the map; adjust Mapbox compass `marginTop` below `SpotFilterBar` so rotated compass never collides with filter pills.
  - **Android (`Material`):** Material 3 pill chips (`Material` + `InkWell` with opaque elevated surface in light/dark themes) over the map; adjust `mapboxMap.compass.updateSettings(CompassSettings(marginTop: ...))` cleanly below `SpotFilterBar`.
  - Selecting a new filter updates the UI highlight immediately, tracks `_activeFilter`, swaps `"spots"` data via `setStyleSourceProperty`, and logs `map_filter_changed` once via `AnalyticsService.logMapFilterChanged(filter: filter.wireValue)`.
- **Edge Cases & Offline Behavior:**
  - **100% Offline Filtering:** Cold-start offline seed (`assets/spots.geojson`) + local `compute()` derivation ensure switching between **All**, **Bike Corrals**, and **Sidewalk Racks** works with zero network connectivity.
  - **Rapid Taps / Async Race Guard:** `SpotsRepository` deduplicates concurrent derivations per `SpotFilter`; `ParkingMapScreen` checks `mounted`, `_mapboxMap != null`, and a monotonic filter request token after `await` before calling `setStyleSourceProperty`.
  - **Remote Sync While Filtered:** When `onSpotsUpdated` fires while `_activeFilter != SpotFilter.all`, `ParkingMapScreen` resolves `getGeoJsonUriForFilter(_activeFilter)` (rebuilding from the freshly synced `bike_spots.geojson`) rather than overwriting `"spots"` with the unfiltered `All` URI.
  - **No-Op Re-Tap:** Tapping the already-selected filter pill is a no-op and does not fire duplicate `map_filter_changed` events.
- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - **Tap Targets:** Every pill in `SpotFilterBar` enforces `>=44x44` pt (iOS) / `>=48x48` dp (Android), and `spots-singles` `TapInteraction` `radius` (`14.5` iOS / `16.5` Android) enforces `>=44pt` / `>=48dp` effective touch targets.
  - **Calm Frosted Surface & Text (`>=4.5:1` AA):**
    - Unselected pill uses a frosted surface (`#F2FFFFFF` with `#1E293B` text & `#E2E8F0` hairline border in light mode; `#F01E293B` with `#F1F5F9` text & `#334155` hairline border in dark mode).
    - Selected pill uses **`#1E63B5`** (`All` / `Sidewalk Racks`) or **`#13795B`** (`Bike Corrals`) with `#FFFFFF` text (both exceed `4.5:1` AA contrast with white).
  - **Semantics:** Wrap each pill in `MergeSemantics` + `Semantics(button: true, selected: isSelected, label: filter.semanticsLabel)`.
  - **Dynamic Text Scaling:** Horizontal `SingleChildScrollView` renders without overflow or clipped labels at `2.0x` text scaling on a `320x480` viewport.

---

## 3. Architecture & File Boundaries
Designed for **0% UI-file conflict** with Wave 2 `DEV-P1-1` (`lib/features/review_prompt/`, `lib/main.dart`, `pubspec.yaml`):

- **Create:**
  - `lib/core/models/spot_filter.dart` (`SpotFilter` enum, `wireValue`, `label`, `semanticsLabel`, and `isBikeCorralFeature` / `matchesProperties` predicate)
  - `lib/features/map/widgets/spot_filter_bar.dart` (accessible top `SafeArea` horizontal `SingleChildScrollView` pill bar)
  - `lib/features/map/widgets/map_zoom_controls.dart` (single-pointer WCAG 2.5.1 `+` / `-` zoom buttons)
  - `lib/features/map/widgets/map_status_banner.dart` (dismissible `Semantics(liveRegion: true)` status/error banner)
  - `test/core/spots_repository_filter_test.dart` (`12` unit tests for `SpotFilter` predicate, `getGeoJsonUriForFilter` `Isolate.run` derivation across real `assets/spots.geojson` `837` / `35,975` split, cache hit, `.filter.tmp` failure cleanup, concurrent deduplication, and invalidation on `syncRemoteSpotsInBackground()`)
  - `test/features/map/spot_filter_bar_a11y_test.dart` (`9` widget & WCAG accessibility tests for `SpotFilterBar`, `MapZoomControls`, `MapStatusBanner`, `AdaptiveFab`, cluster/marker contrast, and `2.0x` `@ 320x480`)
  - `test/features/map/parking_map_screen_a11y_test.dart` (`4` screen-level tests for loading focus/semantics isolation, `Tab` traversal + keyboard activation order, and `2.0x` `@ 320x480` / `480x320` safe-area non-overlap)
- **Modify:**
  - `lib/core/data/spots_repository.dart` (add `getGeoJsonUriForFilter(SpotFilter filter)`, `Isolate.run` derivation + `.filter.tmp` atomic rename, generation guard, and derived-file invalidation when remote sync updates `bike_spots.geojson`)
  - `lib/core/analytics/analytics_service.dart` (add `logMapFilterChanged({required String filter})` — additive method only)
  - `lib/features/map/parking_map_screen.dart` (enable gestures keeping `pitchEnabled: false`, apply `spots-singles` expression styling + `spots-singles-hit` & `spots-cluster-hit` tap layers + `#0F4C5C` cluster strokes, render `SpotFilterBar`, `MapZoomControls`, and `MapStatusBanner`, adjust compass `marginTop`, enforce deterministic `FocusTraversalGroup`/`OrdinalSortKey` ordering and loading focus/semantics isolation, swap `"spots"` URI on filter tap & filter-aware `onSpotsUpdated`, log `map_filter_changed`)
  - `lib/features/map/widgets/adaptive_fab.dart` (landscape `SafeArea` padding offsets, `>=3:1` borders, explicit `focusColor`)
  - `test/core/analytics_service_test.dart` (add assertion verifying `logMapFilterChanged(filter: ...)` emits `'map_filter_changed'` with `{'filter': ...}`)
- **Do Not Touch (Conflict Guard):**
  - Do not modify `lib/main.dart`, `pubspec.yaml`, or `lib/features/review_prompt/` (reserved for `DEV-P1-1` in Wave 2).
  - Do not modify `lib/core/models/parking_spot.dart` or `lib/features/spot_details/` (reserved for `DEV-P2-1` in Wave 3).
  - Do not alter existing `AnalyticsService` methods (`logParkingDetailsViewed`, `logNavigationStarted`) or any review-prompt methods added by `DEV-P1-1`.
  - Do not modify `ios/Runner.xcodeproj/project.pbxproj`.

---

## 4. Analytics & Conversion Events
Emitted strictly via `AnalyticsService` on user tap (never inside `Widget.build()`).

| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event / Ads Conversion? |
| :--- | :--- | :--- | :--- |
| `map_filter_changed` | Once when user taps a different `SpotFilter` pill in `SpotFilterBar` | `filter` (`'all'` \| `'corrals'` \| `'racks'`) | No |

---

## 5. Verification Plan
- [x] `flutter analyze` passes with zero errors or warnings (`No issues found!`).
- [x] `flutter test` passes (`78/78` total suite tests including `12` in `spots_repository_filter_test.dart`, `9` in `spot_filter_bar_a11y_test.dart`, `4` in `parking_map_screen_a11y_test.dart`, and `analytics_service_test.dart`).
- [x] Verified in `flutter_a11y_agent` review (`0` remaining MUST-FIX or SHOULD-FIX issues; confirms `>=44x44` pt iOS / `>=48x48` dp Android pill, cluster, zoom & pin hit targets, `#0056B3` / `#006B47` / `#0F4C5C` contrast, single-pointer `MapZoomControls`, `MergeSemantics` selected flags, loading focus/semantics trap, and `2.0x` text scale at `320x480`).
- [ ] Manual verification checklist:
  - On iOS Simulator & Android Emulator: verify rotate, double-tap zoom in, two-finger double-tap zoom out, quick zoom, and pinch-pan work smoothly while 3D pitch remains locked.
  - Toggle **All** -> **Bike Corrals** -> **Sidewalk Racks** offline and online: confirm camera viewport stays fixed, cluster `point_count` bubbles reflect filtered counts (`837` corrals / `35,975` sidewalk racks), emerald `#007A52` corrals (`r=11`) stand out visually from `#0056B3` racks (`r=8`), compass clears `SpotFilterBar` when rotated, enlarged `spots-singles-hit` opens `ParkingSpotDetails` reliably, and GA4 DebugView logs `map_filter_changed`.
