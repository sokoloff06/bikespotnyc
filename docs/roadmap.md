# BikeSpotNYC Product & Growth Roadmap

## North Star & Core Funnel
**Goal:** Help NYC cyclists reliably find nearby bicycle parking and navigate to a rack with minimal friction, driving repeat organic usage and efficient paid acquisition.

**Core Funnel:**
`App Install` → `Map Loaded (spots rendered)` → `parking_details` (rack tapped) → `navigation` (turn-by-turn directions launched) → `Repeat Weekly Ride`

---

## Baseline Metrics Snapshot
*Refreshed `2026-12-16` by `growth-analyst` across GA4 (`2025-10-02`–`2026-12-15`), Google Ads (`2025-10-01`–`2026-12-16`), Google Play Console, App Store Connect, and Crashlytics. Full tables in [.agents/skills/bikespot-growth/references/baseline-snapshot.md](../.agents/skills/bikespot-growth/references/baseline-snapshot.md).*

| Channel / Metric | Identifier / Scope | Baseline Value | Last Updated | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **GA4 Property** | `accounts/370181221` / `properties/507306449` (`bikespot-nyc`) | **iOS all-time:** `311` active users, `310` new, `1,101` sessions (`84.2%` engaged); **30d (`11/16–12/15`):** `19` active (`8` new), `88.8%` engaged<br>**Android all-time:** `282` active users, `281` new, `580` sessions (`64.7%` engaged); **30d:** `18` active (`16` new), `37.8%` engaged<br>**Stickiness (30d):** `DAU/MAU 1.68%`, `WAU/MAU 8.37%` | `2026-12-16` | **Funnel:** iOS `64.8%` (`201/310`) view details & `19.0%` (`59/310`) navigate vs. Android `14.2%` (`40/281`) details, `5.3%` (`15/281`) navigate, & `53.0%` (`149/281`) `app_remove`. Linked to Ads `1419337943` & `9831047929`. |
| **GA4 Key Events** | `navigation`, `parking_details` (+ `12` others configured) | **iOS all-time:** `2,045` `parking_details` (`201` users), `131` `navigation` (`59` users)<br>**Android all-time:** `253` `parking_details` (`40` users), `33` `navigation` (`15` users)<br>**30d:** iOS `3` `navigation` (`2` users); Android `1` `navigation` (`1` user) | `2026-12-16` | `parking_details` fires inside `ParkingSpotDetails.build()` (`v1.1.4+13` bug — keep off Key Events until moved). `7` unused/template Key Events (`session_start`, `view_item`, `add_to_cart`, etc.) should be cleaned up. |
| **Google Ads** | Client: `9831047929` (`[DaD]sokolovv`)<br>MCC: `1419337943`<br>BigQuery: `bikespot-nyc:google_ads` | **All-time spend:** `$473.77` (`$307.35` Android / `$166.42` iOS)<br>**Android (`23082239735`):** `8,185` impr, `481` clicks, `104.0` inflated conv (`69` Play Download + `35` `first_open` = `$8.78` true CPA; 90d `$10.56`; 30d `$12.91` on `$25.83`)<br>**iOS (`23244581198`):** `17,878` impr, `317` clicks, `6.0` conv (`$27.74`; `0.0` Jun–Dec across `$76.35`) | `2026-12-16` | Linked to GA4 (`81` Android users attributed; `0` iOS). **Network bias:** Android `98.4%` Display (`CONTENT`), `$0.19` Search (`2` clicks); iOS `68.2%` Display, `31.5%` YouTube, `$0.50` Search (`1` click). Explorer API access live on `bikespot-nyc`. |
| **Google Play** | `com.visokolov.bikespotnyc` | **Live:** `1.1.4` (`versionCode 13`, `completed` on `production` & `internal`)<br>**Ratings/Reviews:** `0` written reviews<br>**Stats (`pubsite`):** `27.4%` Store CVR (`65/237`, Apr–Dec), `91` installs vs. `87` uninstalls, `56` active devices (`12/10`)<br>**Vitals:** `v1.1.3` (`12`) Protobuf/Firebase Perf crash (`MessageSchema.reflectField`, `18` crashes / `9` users all-time; `6` / `3` in `11/15–12/13`, last `12/12`, fixed in `1.1.4+13`) | `2026-12-16` | Top pain/gap: high early churn (`app_remove`) from pre-`1.1.4` startup crash + accidental AdMob banner taps from car-driver headline `"Find Free Parking Near You"`. `list_anomalies` = `0`. |
| **App Store** | `com.visokolov.bikespotnyc`<br>Apple App ID: `6753570808` | **Live:** `1.1.3` (`READY_FOR_SALE`, `2026-10-16`; `9` builds total)<br>**Ratings/Reviews:** `0` written reviews<br>**Analytics reports:** `0` configured requests (`[]`) | `2026-12-16` | **Listing (`en-US`):** Subtitle `"Find bike parking in NYC"`, keywords `"bike, bicycle, parking, nyc, new york, new york city, racks, rack, parking spot"`. ODM (`3.7.0`) present via SPM, but `OTHER_LDFLAGS` lacks `$(inherited)` & `-lc++`. |

---

## Now (`P0` — Fix Measurement, Stop Ad Waste & Stabilize Core)

1. **Multi-Agent Gitflow, Docs & Growth Ops Setup (`product-strategist`, `growth-analyst`)** — `done`
   - `develop`/`master` Gitflow, `AGENTS.md`, `docs/specs/_template.md`, `.agents/agents/*`, `.agents/skills/bikespot-growth/`, `.agents/skills/bikespot-ads-ops/`, and baseline snapshot committed.
2. **Marketer / Ads Ops `P0`: Clean Conversion Bidding & Stop Low-Intent AdMob Spend (`MKT-P0-1`..`MKT-P0-5`)** — `ready (validated dry-runs)`
   - **`P0.1` (`API`, validated):** Set `customers/9831047929/conversionActions/7328798332` (`Install`, `GOOGLE_PLAY_DOWNLOAD`) to `primary_for_goal = false` so `customers/1419337943/conversionActions/7341254314` (`Android First open`) is the sole Android Primary install conversion (eliminates double-counting).
   - **`P0.2` (`API`, validated):** Fix misclassified iOS `PURCHASE` conversions — set `customers/9831047929/conversionActions/7375421216` (`iOS session_start`) to `primary_for_goal = false`, `category = PAGE_VIEW`, and `customers/1419337943/conversionActions/7446051533` (`iOS navigation`) to `primary_for_goal = false`, `category = ENGAGEMENT` (optionally enable `7446237288` `Android navigation` as Secondary `ENGAGEMENT`). Keep `7375421225` (`iOS First open`) Primary.
   - **`MKT-P0-1` & `MKT-P0-2` (Control Android `CONTENT` 98.4% waste):** After `P0.1` and confirming `v1.1.4+13` Play crash-free stability, lower `23082239735` daily cap `$50 -> $10/day`, add Target CPI (`$5.50` vs. true `$8.78` historical), apply account-level **Content Suitability** exclusions (parked domains, sensitive/gaming app placements), and graduate to In-App Action optimization (`navigation`) once Android reaches >=`15` `navigation` events/30d. Fix `PRESENCE_OR_INTEREST -> PRESENCE` and remove `"aaa"` on paused `23847787387`.
   - **`MKT-P0-3` & `MKT-P0-4` (iOS Attribution & Search Intent):** Pause or cap Google Ads `Bikes - iOS ACi` (`23244581198`, `0` conversions in 7 months; Google Ads cannot serve Apple App Store Search) and shift `$15–$25/mo` to **Apple Search Ads** in NYC (`[bike parking nyc]`, `[nyc bike map]`, `[bike racks near me]`). Verify `bikespotnyc (ios)` SKAdNetwork schema in GA4 Admin (`1`=`first_open`, `2`=`navigation`). *(Firebase remains sole iOS SKAdNetwork owner; see [docs/specs/appsflyer-attribution.md](./specs/appsflyer-attribution.md) before connecting any MMP.)*
   - **`MKT-P0-5` (Replace Car-Driver Bait & Developer-Speak Assets):** Pause headline `"Find Free Parking Near You"` (`$53.82`, attracts car drivers), description `"My App Allows Users..."` (`$57.61`), and low-performing `2025-10-03` iOS generated images (`14.57` spent, `0` conv). Add cyclist-explicit headlines (`NYC Bike Rack & Corral Map`, `36,800+ Free NYC Bike Racks`, `Find NYC Bike Racks Fast`, `Lock Your Bike Near Any Block`, `Free Offline NYC Bike Parking`), benefits-focused descriptions, and one **15s `9:16` vertical** demo video for Shorts/portrait inventory.
3. **Developer `P0`: Validate/Fix iOS On-Device Measurement (`DEV-P0-1`)** — `planned`
   - **Audit Finding:** `GoogleAdsOnDeviceConversion` (`3.7.0`) is present via SPM (`GoogleAppMeasurement` `13.0.1`), and Firebase iOS (`6753570808`, `KX5V8R5D9N`) uses de-identified event-based ODM. However, `ios/Runner.xcodeproj/project.pbxproj` (`Profile` L416, `Debug` L600, `Release` L627) sets `OTHER_LDFLAGS = "-ObjC";` without `"$(inherited)"` and `"-lc++"`, risking `[I-ACS023279] GoogleAdsOnDeviceConversion framework is not linked`.
   - **Fix:** Update `OTHER_LDFLAGS` to `("$(inherited)", "-ObjC", "-lc++")`, validate with `-FIRDebugEnabled` + binary symbol check (`ODCConversionManager`), and archive/upload iOS `v1.2.0` to TestFlight/App Store (still on `1.1.3`). *(Prerequisite for `P2.9` AppsFlyer SPM linking; do NOT replace ODM while Google Ads bids on Firebase `First open`.)*
4. **Developer `P0`: Modularize `lib/` & Centralize Analytics (`DEV-P0-2`)** — `planned`
   - Split flat `lib/` into `lib/core/` (`lib/core/analytics_service.dart`) and `lib/features/` so parallel feature worktrees avoid merge collisions on `lib/parking_map_screen.dart`. *(Design `lib/core/analytics_service.dart` as a multi-sink facade so `P2.9` AppsFlyer plugs in without touching UI files.)*
   - Fix the `parking_details` instrumentation bug by removing `logEvent('parking_details')` from `ParkingSpotDetails.build()` and emitting it **once** per tap inside `_navigateToDetails(ParkingSpot)` (adding `rack_type`), and remove redundant `lib/blueprint.md` (root `blueprint.md`) when bumping `pubspec.yaml`.
5. **Developer `P0`: Instant Offline-First Cold Start (`DEV-P0-3`)** — `planned`
   - Render bundled `assets/spots.geojson` (`36,812` spots) immediately on first launch or offline startup while syncing `/files/bike_spots.geojson` from `firebase_storage` asynchronously (addresses `37.8%` Android engagement & underground/dead-zone startup).

---

## Next (`P1` & High-ROI `P2` — Prioritized by Effort vs. Impact)

### `P1`: Social Proof & Organic Referral Without Hurting Engagement
1. **`DEV-P1-1` & `MKT-P1-1` — A/B-Tested Indie-Developer Review & Share Prompt** *(Effort: Low–Med | Impact: High)* — `planned`
   - **Evidence:** `0` written reviews on both Google Play (`com.visokolov.bikespotnyc`) and App Store Connect (`6753570808`) despite `201` activated iOS users, starving organic ASO and lowering paid CVR (`27.4%` Play CVR).
   - **Implementation (`DEV-P1-1`):** Add `in_app_review`, `firebase_remote_config`, and `share_plus`. Increment local `nav_count` when `Navigate` starts (without delaying directions), then show a non-gated card on **`AppLifecycleState.resumed`** after the user's 2nd navigation:
     - *Copy:* *"Hi! I'm an individual developer maintaining BikeSpot NYC for free. If it's been useful on your rides, leaving a quick rating or sharing it with a fellow NYC cyclist really helps spread the word!"*
     - *Actions:* **Rate BikeSpot** (`InAppReview.requestReview()` / `openStoreListing`), **Share with a Cyclist** (native share sheet), **Not Now** (`90`-day cooldown, max `2`/yr). Store-policy safe (no positive/negative sentiment gating).
   - **Experiment (`MKT-P1-1`):** Gate behind Firebase Remote Config `review_prompt_variant` (`50%` `"off"` control vs. `50%` `"after_2_navs"` treatment); log `review_prompt_shown` and `review_prompt_action` (`rate`/`share`/`dismiss`), with **7-day user retention** & **`navigation`/user** as primary non-degradation guardrails.

### `P2`: Product & Growth Roadmap Ranked by Effort vs. Impact
2. **`P2.1` (`DEV-P2-1`) — Unlock Bundled `spots.geojson` Street Metadata + 1-Tap Street View / Look Around** *(Tier 1 | Effort: **Low** `0.5–1d` | Impact: **Very High**)*
   - Parse fields already present in `assets/spots.geojson` (`ifoaddress`, `onstreet`, `fromstreet`, `tostreet`, `side_of_st`, `ntaname`, `boroname`) into `ParkingSpot` and replace raw `S.0032922` site titles in `AdaptiveDetailsBody` with human block directions (e.g., *"In front of 400 W 17 St (S side, 9 Ave – 10 Ave), Chelsea"*) plus a 1-tap external Street View/Look Around check to lift `parking_details -> navigation` (`29.4%` iOS).
3. **`P2.2` (`DEV-P2-2`) — Re-Enable Map Zoom/Rotate Gestures & Highlight Bike Corrals (`837`) vs. Sidewalk Racks (`35,975`)** *(Tier 1 | Effort: **Low** `0.5–1d` | Impact: **High**)*
   - `lib/parking_map_screen.dart` currently disables `doubleTapToZoomInEnabled`, `quickZoomEnabled`, and `rotateEnabled` in `GesturesSettings`; restore standard one-handed map ergonomics and add a distinct layer style + filter chip for `Bike Corral` (`837` high-capacity in-street racks) vs. `Sidewalk Racks`.
4. **`P2.3` (`DEV-P2-3`) — Destination / Address Search ("Check Racks Before I Ride")** *(Tier 1 | Effort: **Low–Med** `1–1.5d` | Impact: **Very High**)*
   - Let cyclists search an NYC address, subway station, or neighborhood via Mapbox Geocoding (reusing `MAPBOX_ACCESS_TOKEN`) before leaving home to break out of GPS-only usage and raise `DAU/MAU` (`1.68%`) / `WAU/MAU` (`8.37%`).
5. **`P2.4` (`DEV-P2-4`) — "Where I Locked Up" Saved Pin, Rack Photo & Optional Park Timer + Favorites** *(Tier 2 | Effort: **Medium** `1.5–2d` | Impact: **High**)*
   - Local-first `SharedPreferences`/`sqflite` flow: 1-tap *"Locked here"* drops a remembered rack pin, stores a quick photo/note, and sets an optional reminder timer for errands/e-bikes, turning BikeSpot into an every-ride habit.
6. **`P2.5` (`MKT-P2-1`) — App Store & Play Store ASO Screenshot & Copy Refresh** *(Growth | Effort: **Low** `0.5d` | Impact: **High**)*
   - Refresh screenshots and subtitles/short descriptions on both stores (`BikeSpot NYC`) to highlight `36,800+ DOT Racks & Corrals`, block-level street locations, offline NYC reliability, and 1-tap Apple/Google Maps routing before scaling Apple Search Ads.
7. **`P2.9` (`DEV-P2-8` & `MKT-P2-2`) — AppsFlyer MMP Attribution, Apple Search Ads `AdServices` & OneLink Referral Tracking** *(Growth / Infra | Effort: **Low–Med** `1d` | Impact: **Medium–High** — sequenced after `DEV-P0-1`, `DEV-P0-2`, `P0.1`/`P0.2` & `MKT-P0-3`)* — `spec ready`
   - **ROI & Tier Fit:** At `$35.87`/30d spend and `24` new installs/30d (`$473.77` all-time), **AppsFlyer Zero + 12,000 free non-organic conversions Welcome Package** covers Year-1 Apple Search Ads (`AdServices` keyword -> `navigation` cohort attribution) and **OneLink** deferred deep linking / QR referral links (pairing with `DEV-P1-1` *"Share with a Cyclist"* and `r/NYCbike` posts) at `$0` (`~$0.07`/paid conv on Growth plan thereafter).
   - **Guardrails & Dependencies ([docs/specs/appsflyer-attribution.md](./specs/appsflyer-attribution.md)):** Plugs strictly into `lib/core/analytics_service.dart` (`DEV-P0-2`, zero `build()` calls, `APPSFLYER_DEV_KEY` via gitignored `api_keys.json` / `API_KEYS_JSON_BASE64`); uses pure SwiftPM (`appsflyer_sdk: ^7.0.2+2` + `DEV-P0-1` `OTHER_LDFLAGS`) and a first-party Swift `ATTrackingManager` channel sequenced after Location permission; keeps **Firebase** as sole iOS `SKAdNetwork` owner (`setDisableSKAdNetwork(true)` on AppsFlyer) and keeps **Firebase `First open`** (`7341254314` / `7375421225`) as sole Google Ads `Primary` `DOWNLOAD` conversions (AppsFlyer postbacks `Secondary` only). Requires App Store Privacy ("Used for Tracking") & Play Data Safety (`AD_ID`) updates prior to release.

---

## Later (Medium/High-Effort `P2` Moat Features)

- **`P2.6` (`DEV-P2-5`) — Secure & Covered Parking Layer (Oonee Pods, DOT Secure Hubs, NYC Commercial Garage Bike Parking)** *(Tier 2 | Effort: **Medium** `2–3d` | Impact: **Very High**)*
  - Directly answers the `#1` `r/NYCbike` pain point (theft anxiety for e-bikes and commuter bikes) via a curated GeoJSON overlay hosted alongside `bike_spots.geojson` in `firebase_storage`, differentiating BikeSpotNYC from Google Maps.
- **`P2.7` (`DEV-P2-6`) — NYC DOT Protected Bike Lane Overlay & Live Citi Bike Open-Dock GBFS Toggle** *(Tier 2 | Effort: **Medium** `2–3d` | Impact: **Medium–High**)*
  - Optional map layer toggles so cyclists can pick racks directly along protected bike lanes or inspect public Citi Bike GBFS dock availability.
- **`P2.8` (`DEV-P2-7`) — Anonymous 1-Tap Crowd Verification & Missing/Damaged Rack Reports** *(Tier 2 | Effort: **High** `4–5d` | Impact: **High Long-Term**)*
  - Add *"Still there"*, *"Missing / Construction"*, *"Loose bolts"*, and optional rack photo uploads backed by Firestore + Firebase Storage + App Check (`firestore-rules-author` security rules) once `P2.1–P2.6` increase active rider density.

---

## Active Specs Tracker
| Spec | Status | Branch / Worktree | Notes |
| :--- | :--- | :--- | :--- |
| `_template.md` | Template Ready | — | Copy to `docs/specs/<feature-slug>.md` before implementation |
| `dev-p0-1-ios-odm-linker` *(proposed)* | Planned (`P0`) | — | Fix `OTHER_LDFLAGS` (`$(inherited)`, `-lc++`), validate ODM via `-FIRDebugEnabled`, ship iOS `1.2.0` |
| `dev-p0-2-analytics-modularize` *(proposed)* | Planned (`P0`) | — | Extract `lib/core/analytics_service.dart`, move `parking_details` to tap, remove legacy `blueprint.md` |
| `dev-p1-1-review-prompt-ab` *(proposed)* | Planned (`P1`) | — | Remote Config `review_prompt_variant` + non-gated indie `in_app_review` & share prompt |
| `dev-p2-1-street-metadata` *(proposed)* | Planned (`P2.1`) | — | Expose `ifoaddress`/`onstreet`/`fromstreet`/`tostreet`/`ntaname` + 1-tap Street View |
| [appsflyer-attribution.md](./specs/appsflyer-attribution.md) | Spec Ready (`P2.9`) | — | Sequenced after `DEV-P0-1..2` & `MKT-P0-3`: AppsFlyer v7 pure-SPM + first-party ATT, Firebase sole SKAN/Ads Primary owner, OneLink & ASA `AdServices` |
