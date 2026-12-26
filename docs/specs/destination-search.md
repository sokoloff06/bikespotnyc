# Feature Spec: Destination Search & Seamless Cross-App Sharing

- **Slug:** `destination-search`
- **Roadmap ID:** `DEV-P2-3` (`P2.3`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Implemented on develop (Wave 3)` *(merged in `b735c31`; awaiting `v1.4.0` release)*
- **Target Module(s):** `lib/features/search/`, `lib/features/map/parking_map_screen.dart`, `lib/core/analytics/analytics_service.dart`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/com/visokolov/bikespotnyc/MainActivity.kt`, `ios/Runner/Info.plist`, `ios/Runner/AppDelegate.swift`, `pubspec.yaml`

---

## 1. Problem & Evidence
- **User Problem:** BikeSpotNYC previously operated as a GPS-only map, forcing cyclists to pan across boroughs manually before a ride. Most cyclists discover their destination first in **Google Maps, Apple Maps, Instagram, Safari, Yelp, or iMessage/WhatsApp** and should never have to re-type an address from memory.
- **Evidence:** Low repeat stickiness in GA4 (`properties/507306449`): `DAU/MAU 1.68%`, `WAU/MAU 8.37%`. Pre-ride destination lookup is the highest-leverage utility unlock without additional paid ad spend.

---

## 2. User Experience & Cross-App Entry Paths
1. **System Share Sheet & Map Link Intents (*"Share -> BikeSpot NYC"*):**
   - **Android:** `ACTION_SEND` (`text/plain`) + `ACTION_VIEW` (`geo:` and `bikespotnyc://`) intent filters on `.MainActivity`, bridged over `MethodChannel('com.visokolov.bikespotnyc/incoming_destination')` on cold start and `onNewIntent`.
   - **iOS:** `CFBundleURLTypes` (`bikespotnyc://` and `geo:`) forwarded from `AppDelegate.swift` over the same channel. *(iOS Share Extension to receive arbitrary `text/plain` from Safari/Google Maps can be added as a follow-up target.)*
2. **Privacy-Safe 1-Tap `"Paste map link or address"` Action:**
   - Never auto-reads clipboard on launch/resume (avoids iOS 16+ system pasteboard banner). Users tap the Paste chip inside `DestinationSearchSheet`.
   - `SharedDestinationParser` extracts coordinates or clean venue queries from Google Maps URLs (`@lat,lng`, `/maps/place/<Name>/@lat,lng`, `q=`), Apple Maps URLs (`ll=`, `coordinate=`, `address=`), `geo:` URIs, `bikespotnyc://` URLs, raw `"lat, lng"` coordinates, and multi-line shared venue messages (stripping `maps.app.goo.gl` shortlinks automatically).
3. **Hybrid Online + Offline NYC Search (`DestinationSearchService`):**
   - **Online:** Mapbox Geocoding v5 bounded to NYC (`bbox=-74.2591,40.4774,-73.7002,40.9176`), biased to live GPS (or Midtown), reusing `MAPBOX_ACCESS_TOKEN`.
   - **Offline Fallback:** Isolate-indexed NYC neighborhoods (`ntaname`), streets (`onstreet`), and sample rack addresses (`ifoaddress`) derived from `SpotsRepository.getInitialGeoJsonUri()`.
   - **Recent Destinations:** Up to `5` persisted entries in `SharedPreferences` (`recent_destinations_v1`) with 1-tap re-selection and Clear action.
4. **Map Overlay & Destination Pin:**
   - Standard portrait (`height >= 520`): 2-row top overlay (`MapSearchBar` + `SavedSpotsPillButton` above `SpotFilterBar`).
   - Compact/landscape (`height < 520`): single horizontal scroll strip keeping `_topOverlayHeight` compact so `MapZoomControls`, `AdaptiveFab`, and `SpotDetailsSheet` never overlap at `2.0x` text scale.
   - Selecting a destination flies Mapbox to `zoom: 16.5` and renders a high-contrast crimson pin (`#DC2626`, white halo) above `spots-singles`.
5. **Accessibility Requirements:**
   - `>=48x48` dp (Android) / `>=44x44` pt (iOS) tap targets across search pill, Clear button, Paste chip, result rows, and Close button.
   - `SemanticsRole.dialog`, `scopesRoute`, `namesRoute`, `header: true`, and `liveRegion: true` while searching.

---

## 3. Architecture & File Boundaries
- **Create:**
  - `lib/features/search/shared_destination_parser.dart`
  - `lib/features/search/destination_search_service.dart`
  - `lib/features/search/incoming_destination_bridge.dart`
  - `lib/features/search/widgets/map_search_bar.dart`
  - `lib/features/search/widgets/destination_search_sheet.dart`
  - `test/features/search/destination_search_test.dart`
- **Modify:**
  - `pubspec.yaml` (add direct dependency `http: ^1.6.0`)
  - `lib/core/analytics/analytics_service.dart` (`logDestinationSearched`)
  - `lib/features/map/parking_map_screen.dart` (search header, destination pin layer, incoming intent bridge)
  - `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/com/visokolov/bikespotnyc/MainActivity.kt`
  - `ios/Runner/Info.plist`, `ios/Runner/AppDelegate.swift`

---

## 4. Analytics & Conversion Events
| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event? |
| :--- | :--- | :--- | :--- |
| `destination_searched` | Once when user selects a destination result, pastes a link that resolves directly, shares from another app, or picks a recent | `source` (`query` \| `paste` \| `share_intent` \| `recent`), `result_type` (`mapbox` \| `offline_local` \| `coordinates`) | No |

---

## 5. Verification Plan
- [x] `dart analyze` passes with zero issues.
- [x] Unit tests cover `SharedDestinationParser`, Mapbox Geocoding bbox URL + offline fallback, recent destinations capped at 5, and `DestinationSearchSheet` Paste button & WCAG guidelines.
- [x] `parking_map_screen_a11y_test.dart` verifies deterministic `Tab` order and zero overlap/overflow at `320x480` & `480x320` (`2.0x` text scale).
- [x] `flutter_a11y_agent` review passes.
