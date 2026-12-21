# Feature Spec: Street-Level Rack Metadata & 1-Tap Street View / Look Around

- **Slug:** `street-metadata-street-view`
- **Roadmap ID:** `DEV-P2-1` (`P2.1`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Implemented on develop (Wave 3)` *(street metadata shipped in `1.3.0+19`; pull-up `SpotDetailsSheet` + 1-tap `StreetViewLauncher` added in Wave 3)*
- **Target Module(s):** `lib/core/models/parking_spot.dart`, `lib/features/spot_details/`, `lib/core/analytics/analytics_service.dart`, `test/`

---

## 1. Problem & Evidence
- **User Problem:** When cyclists tap a rack pin, `AdaptiveDetailsBody` (`lib/adaptive_details_body.dart:66-75`) displays the opaque NYC DOT identifier `S.0032922` as the headline, a 2-letter borough code (`"Borough: MN"`), and `"Rack Type: Bike Corral"`. Riders cannot see which exact street address, cross-streets, sidewalk side, or neighborhood the rack sits on, nor visually inspect curb/scaffolding/lighting conditions before locking up.
- **Evidence (Refreshed `2026-12-16`):**
  - **Funnel Drop-Off (`properties/507306449`):** Only **`29.4%`** of iOS users who view `parking_details` (`59 / 201`) and **`37.5%`** of Android users (`15 / 40`) tap `navigation` (`131` vs `2,045` events on iOS; `33` vs `253` on Android).
  - **Zero-Cost Bundled Data (`assets/spots.geojson`, `36,812` spots):** Inspection of `assets/spots.geojson` confirms every feature already includes rich NYC DOT properties currently ignored by `ParkingSpot.fromJson`: `ifoaddress`, `onstreet`, `fromstreet`, `tostreet`, `side_of_st`, `ntaname`, `boroname`, `program`, and `date_inst` (verified across `S.0032922`, `S.0000665`, `S.0005477`, `S.0026204`).
  - **Real Data Caveats Observed in `assets/spots.geojson`:**
    - `ifoaddress` can be `null` (e.g., `S.0026204` has `onstreet: "10 Avenue"`, `fromstreet: "W 48 Street"`, `tostreet: "W 49 Street"`, `ifoaddress: null`).
    - `onstreet`, `fromstreet`, `tostreet`, and `side_of_st` can each independently be `null`.
    - `date_inst` uses `"1900/01/01"` as a legacy unknown-date sentinel on older racks (e.g., `S.0000665`, `S.0047576`).

---

## 2. User Experience & Acceptance Criteria
- **Happy Path:**
  1. Cyclist taps any rack on the map (`single-spot-tap`).
  2. `ParkingSpotDetails` / `AdaptiveDetailsBody` displays human-readable street context instead of raw `site_id`:
     - **Primary Title:** Formatted street address from `ifoaddress` (e.g., `"400 W 17 Street"`), falling back to `onstreet` (e.g., `"10 Avenue"`) or `"${rackType.displayName} · $displayBorough"` if both are missing.
     - **Block & Side Subtitle:** Human-readable side + cross-streets (e.g., `"South side · 9 Avenue – 10 Avenue"`, or `"Between 5 Av & 6 Av"` when `side_of_st` is null).
     - **Neighborhood & Borough Row:** `"$ntaname, $boroname"` (e.g., `"Chelsea-Hudson Yards, Manhattan"`), falling back cleanly if `ntaname` is absent.
     - **Rack Metadata Row(s):** Rack type (`"Bike Corral"` / `"Large Hoop"`), program (`"Bike Corral"` / `"Bike Racks"` when distinct/helpful), valid install year (omitted when `"1900/01/01"` or null), and subtle secondary `"Site ID: S.0032922"` for reference.
  3. **1-Tap Street View / Look Around:** Alongside **Navigate**, cyclist taps **Street View** (Android) / **Look Around** / **Street View** (iOS) to open external street-level imagery at the rack's `latitude, longitude` (`AnalyticsService.logStreetViewOpened` fires once on tap).
- **Platform Behavior:**
  - **iOS (`Cupertino`):**
    - `CupertinoPageScaffold` + `CupertinoNavigationBar` + scrollable `AdaptiveDetailsBody`.
    - Primary CTA: `CupertinoButton.filled` (**Navigate**).
    - Secondary CTA: `CupertinoButton` (tinted/bordered, **Street View**) launching Apple Maps Look Around / location (`https://maps.apple.com/?ll=$lat,$lng&q=...`) or Google Street View (`comgooglemaps://?center=$lat,$lng&mapmode=streetview` if installed, else `https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=$lat,$lng` in external Safari/Maps via `url_launcher`).
    - Failure alert: `showCupertinoDialog` (`CupertinoAlertDialog`) if no handler can open the URL.
  - **Android (`Material`):**
    - Material 3 `Scaffold` + `AppBar` + scrollable `AdaptiveDetailsBody`.
    - Primary CTA: `ElevatedButton` / `FilledButton` (**Navigate**).
    - Secondary CTA: `OutlinedButton.icon` (**Street View**) launching `google.streetview:cbll=$lat,$lng` via `url_launcher` (`LaunchMode.externalApplication`), falling back to `https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=$lat,$lng`.
    - Failure notice: `ScaffoldMessenger` `SnackBar` if external launch fails.
- **Edge Cases & Offline Behavior:**
  - **Null / Partial GeoJSON Fields:** Nulls in any of the 9 new fields never render `"null"`, trailing punctuation (`", "`), or empty brackets; `"1900/01/01"` sentinel in `date_inst` is treated as unknown and omitted.
  - **Mapbox `Feature.properties` Coercion:** Values read from `feature.properties` (`Map<Object?, Object?>`) are coerced safely (`value is String ? value.trim() : null`) so numeric/null JSON properties never throw type-cast errors.
  - **Offline Resilience:** All street metadata renders **100% offline** from cached `bike_spots.geojson` / bundled `assets/spots.geojson`. If offline when tapping **Street View**, the external handoff or fallback displays a clean non-crashing error notice (`SnackBar` on Android / `CupertinoAlertDialog` on iOS).
- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - Both **Navigate** and **Street View** buttons enforce `>=48x48` dp (Android) / `>=44x44` pt (iOS) tap targets.
  - Clear `Semantics`: mark the street headline with `Semantics(header: true)`, group address/cross-street/neighborhood rows cleanly for VoiceOver/TalkBack reading order, and give the Street View button an explicit label (`"Open Street View for <street title>"`).
  - Wrap details body in `SingleChildScrollView` supporting `200%+` dynamic text scaling with zero overflow and `>=4.5:1` contrast on secondary `siteId` / cross-street metadata.

---

## 3. Architecture & File Boundaries
Requires `DEV-P0-2` merged on `develop` first (`lib/core/models/` and `lib/features/spot_details/`).

- **Create:**
  - `lib/features/spot_details/street_metadata_formatter.dart` (pure formatting helpers for headline, cross-street/side subtitle, neighborhood/borough, and `"1900/01/01"` sentinel filtering)
  - `lib/features/spot_details/street_view_launcher.dart` (iOS & Android external Street View / Apple Maps URI resolution + fallback + mounted-safe error feedback)
  - `test/core/models/parking_spot_test.dart`
  - `test/features/spot_details/street_metadata_formatter_test.dart`
  - `test/features/spot_details/adaptive_details_body_test.dart`
- **Modify:**
  - `lib/core/models/parking_spot.dart` (add nullable `ifoAddress`, `onStreet`, `fromStreet`, `toStreet`, `sideOfStreet`, `neighborhood`, `boroughName`, `program`, `dateInstalled` parsed from GeoJSON properties)
  - `lib/core/analytics/analytics_service.dart` (add `logStreetViewOpened(ParkingSpot spot, {required String platform})`)
  - `lib/features/spot_details/parking_spot_details.dart` (wire `onStreetViewPressed` callback + `AnalyticsService.logStreetViewOpened`)
  - `lib/features/spot_details/widgets/adaptive_details_body.dart` (render formatted street headline, cross-streets/side, neighborhood/borough, program/valid install year, subtle `siteId`, and 1-tap Street View button)
- **Do Not Touch (Conflict Guard):**
  - Do not modify `lib/features/map/parking_map_screen.dart`, `lib/core/data/spots_repository.dart`, `lib/features/review_prompt/` (`DEV-P1-1`), `pubspec.yaml`, or `ios/Runner.xcodeproj/project.pbxproj`.

---

## 4. Analytics & Conversion Events
Emitted strictly via `AnalyticsService` on user tap (never inside `Widget.build()`).

| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event / Ads Conversion? |
| :--- | :--- | :--- | :--- |
| `street_view_opened` | When user taps **Street View** / **Look Around** CTA in `AdaptiveDetailsBody` | `borough`, `site_id`, `rack_type`, `platform` (`ios` \| `android`) | No |

---

## 5. Verification Plan
- [ ] `flutter analyze` passes with zero errors or warnings.
- [ ] `flutter test` passes:
  - `ParkingSpot.fromJson` tests using real `assets/spots.geojson` feature payloads (`S.0032922` full corral, `S.0000665` with `date_inst: "1900/01/01"` and `side_of_st: null`, `S.0005477` with `onstreet/fromstreet/tostreet: null`, `S.0026204` with `ifoaddress: null`).
  - `StreetMetadataFormatter` unit tests confirming zero `"null"` substrings, cardinal side expansion (`N`/`S`/`E`/`W`), and fallback hierarchy.
  - `AdaptiveDetailsBody` widget tests on both iOS (`Cupertino`) & Android (`Material`) covering `2.0x` dynamic text scaling, `street_view_opened` tap callback, and accessibility guidelines (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`).
- [ ] Verified in `flutter_a11y_agent` review.
- [ ] Manual verification checklist:
  - Offline airplane-mode tap on both a Bike Corral (`S.0032922`) and a sparse rack (`S.0026204` / `S.0005477`) displays clean street addresses instead of raw `site_id`.
  - Online tap on **Street View** opens Apple Maps / Google Street View externally on iOS and Android; GA4 DebugView logs `street_view_opened`.
