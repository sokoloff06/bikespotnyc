# BikeSpotNYC Baseline Snapshot (`2025-10-02` – `2026-12-16`)

Refreshed `2026-12-16` from live MCP queries across GA4 (`properties/507306449`), Google Ads (`9831047929` under MCC `1419337943`), Google Play Console (`com.visokolov.bikespotnyc`), App Store Connect (`6753570808`), Firebase (`bikespot-nyc`), and `assets/spots.geojson`.

---

## 1. GA4 Product Funnel & Retention (`accounts/370181221` / `properties/507306449`)

### Platform Summary
| Metric | iOS All-Time (`2025-10-02`–`2026-12-14`) | Android All-Time (`2025-10-02`–`2026-12-14`) | iOS Last 30d (`2026-11-16`–`2026-12-15`) | Android Last 30d (`2026-11-16`–`2026-12-15`) |
| :--- | ---: | ---: | ---: | ---: |
| **Active Users** | 311 | 282 | 19 | 18 |
| **New Users / `first_open`** | 310 (`309` users) | 281 (`281` users) | 8 (`8` `first_open`) | 16 (`16` `first_open`) |
| **Sessions** | 1,101 | 580 | 80 | 37 |
| **Engaged Sessions (% Rate)** | 927 (`84.2%`) | 375 (`64.7%`) | 71 (`88.8%`) | 14 (`37.8%`) |
| **Engagement Duration** | 80,948s | 32,853s | 3,420s | 1,051s |
| **`parking_details` Events (Users)** | 2,045 (`201` = `64.8%` new) | 253 (`40` = `14.2%` new) | 142 (`13`) | 13 (`5`) |
| **`navigation` Events (Users)** | 131 (`59` = `19.0%` new) | 33 (`15` = `5.3%` new) | 3 (`2`) | 1 (`1`) |
| **`app_remove` Events (Users)** | — | 151 (`149` = `53.0%` new) | — | 6 (`6`) |
| **`app_exception` Events (Users)** | 35 (`11`) | 472 (`56`) | — | 15 (`4`) |

- **Stickiness (`2026-11-16` – `2026-12-15`):** `DAU/MAU = 1.68%`, `WAU/MAU = 8.37%`.
- **GA4 Google Ads Attribution (`2025-10-02` – `2026-12-14`):**
  - `Bikes - Android ACi`: `$305.51` cost, `8,086` impr, `477` clicks -> `159` sessions, `81` users attributed in GA4.
  - `Bikes - iOS ACi`: `$166.41` cost, `17,877` impr, `317` clicks -> `0` sessions, `0` users attributed in GA4.
- **Core Funnel Diagnosis:** iOS converts `64.8%` of `first_open` users to `parking_details` and `19.0%` to `navigation` (`84.2%` engaged sessions), whereas Android converts only `14.2%` to `parking_details`, `5.3%` to `navigation`, and loses `53.0%` (`149/281`) to `app_remove` driven by AdMob accidental banner clicks + the pre-`v1.1.4` Protobuf crash.

### Configured GA4 Key Events (`6` Active Post-`MKT-P0-3`, `2026-12-16`) vs. `lib/` Code
- **Emitted centrally via `AnalyticsService` / `FirebaseAnalyticsSink` (`lib/core/analytics/analytics_service.dart` on `develop`):**
  - `navigation` (`borough`, `site_id`, `rack_type`) -> matches `properties/507306449/keyEvents/13260137438` (`custom: true`).
  - `parking_details` (`borough`, `site_id`, `rack_type`) -> moved from `ParkingSpotDetails.build()` to tap inside `_navigateToDetails(ParkingSpot)` (`DEV-P0-2` on `develop`, awaiting store release); keep **off** GA4 Key Events until post-release audit confirms clean 1:1 tap counts.
- **Non-deletable defaults (`5`):** `first_open` (`12236630648`), `in_app_purchase` (`12236630649`), `purchase` (`12236630650`), `app_store_subscription_convert` (`12236630646`), `app_store_subscription_renew` (`12236630647`).
- **Deleted in `MKT-P0-3` (`7` unused template Key Events removed `2026-12-16`):** `session_start` (`12290419702`), `add_to_wishlist` (`12290419697`), `add_to_cart` (`12290419698`), `begin_checkout` (`12290419699`), `view_item` (`12290419700`), `view_item_list` (`12290419701`), `view_search_results` (`12290419703`).

### iOS On-Device Measurement (ODM) Forensic Audit (`DEV-P0-1`)
- **Present:** Commit `83ec4e1` (`v1.1.3+12`, `2026-10-16`) moved iOS to SPM with `firebase_analytics: ^13.0.0` -> `firebase-ios-sdk` `13.0.0` -> `GoogleAppMeasurement` `13.0.1` -> **`GoogleAdsOnDeviceConversion` `3.7.0`** (`ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved`). Firebase iOS app has `appStoreId: 6753570808` and `teamId: KX5V8R5D9N`. No sign-in exists, so de-identified event-based ODM applies (no PII call needed).
- **Gaps to fix:**
  1. `ios/Runner.xcodeproj/project.pbxproj` (`Profile` L416, `Debug` L600, `Release` L627) hardcodes `OTHER_LDFLAGS = "-ObjC";` without `"$(inherited)"` and `"-lc++"`, risking `[I-ACS023279] GoogleAdsOnDeviceConversion framework is not linked`.
  2. Verify `bikespotnyc (ios)` SKAdNetwork schema in GA4 Admin (`MKT-P0-4`) and publish a newer iOS release (`1.1.3` is still live on App Store Connect).

---

## 2. Google Ads (`customer_id: 9831047929` under MCC `1419337943`, `2025-10-01` – `2026-12-16`)

### Campaigns & Performance Windows
- **Sole Paid Channel & `[DaD]` Spend Model:** BikeSpotNYC promotes exclusively in Google Ads under a **`$1.00/day` actual account spend cap** (`[DaD]sokolovv`). Nominal campaign budgets (`$50/d`, `$100/d`) act strictly as relative algorithmic priority weights, not literal daily spend caps. Never stop active campaigns (`23082239735`, `23244581198`), and verify every Google Ads change with the user first.

| Campaign ID & Name | Status / Priority Budget | Bidding / Geo / Lang | Window | Impr | Clicks | CTR | Avg CPC | Cost | Primary Conv | All Conv | Tracked CPA |
|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **`23082239735`** `Bikes - Android ACi` | `ENABLED` / \$50/d priority | `MAXIMIZE_CONVERSIONS` (no tCPI) / `PRESENCE` NYC `1023191` / `en` `1000` | All-Time | 8,185 | 481 | 5.88% | \$0.64 | \$307.35 | 104.0 *(inflated)* | 193.0 | \$2.96 *(real `First open`: \$8.78)* |
| `23082239735` *(90d)* | — | — | `2026-09-17`–`2026-12-16` | 1,915 | 110 | 5.74% | \$0.77 | \$84.50 | 8.0 | 21.0 | \$10.56 |
| `23082239735` *(30d)* | — | — | `2026-11-16`–`2026-12-16` | 942 | 36 | 3.82% | \$0.72 | \$25.83 | 2.0 | 4.0 | \$12.91 |
| **`23244581198`** `Bikes - iOS ACi` | `ENABLED` / \$100/d priority | `MAXIMIZE_CONVERSIONS` (no tCPI) / `PRESENCE` NYC `1023191` / `en` `1000` | All-Time | 17,878 | 317 | 1.77% | \$0.52 | \$166.42 | 6.0 | 6.0 | \$27.74 |
| `23244581198` *(90d / 30d)* | — | — | 90d / 30d | 4,700 / 1,868 | 60 / 18 | 1.28% / 0.96% | \$0.43 / \$0.56 | \$25.80 / \$10.04 | 0.0 / 0.0 | 0.0 / 0.0 | — |
| `23847787387` `Bikes - Android ACi #2` | `PAUSED` / \$15/d priority | `PRESENCE_OR_INTEREST` *(fix to `PRESENCE` + delete `"aaa"` before unpausing)* | All-Time | 0 | 0 | — | — | \$0.00 | 0.0 | 0.0 | — |
| `23124696869` / `23824959086` | `REMOVED` | Legacy ACi drafts | All-Time | 0 | 0 | — | — | \$0.00 | 0.0 | 0.0 | — |

### Conversion Breakdown & Ownership Bugs (`2025-10-01` – `2026-12-16`)
- **Android ACi tracked (`104.0` Primary / `193.0` All):** `Google Play App Download (BikeSpot NYC)` contributed `69.0` Primary / `129.0` All alongside `Android First open` `35.0` Primary / `64.0` All.
- **iOS ACi tracked (`6.0` Primary):** `iOS First open` (`6.0` total: `2.0` in Dec '25, `1.0` Mar '26, `1.0` Apr '26, `2.0` May '26; `0.0` Jun–Dec '26 across \$76.35 spend).
- **Exact Action IDs & Owners to Fix (`P0.1` / `P0.2`):**
  - `7328798332` (`Install`, `GOOGLE_PLAY_DOWNLOAD`, owner `customers/9831047929`): `ENABLED`, `primary=True`, `DOWNLOAD` -> **Change to `primary_for_goal=False`** (so `7341254314` `Android First open` on `1419337943` is sole Primary).
  - `7375421216` (`iOS session_start`, `FIREBASE_IOS_CUSTOM`, owner `customers/9831047929`): `ENABLED`, `primary=True`, **`PURCHASE`** -> **Change to `primary_for_goal=False`, `category=PAGE_VIEW`**.
  - `7446051533` (`iOS navigation`, `FIREBASE_IOS_CUSTOM`, owner `customers/1419337943`): `ENABLED`, `primary=True`, **`PURCHASE`** -> **Change to `primary_for_goal=False`, `category=ENGAGEMENT`**.
  - `7375421225` (`iOS First open`, owner `customers/1419337943`): `ENABLED`, `primary=True`, `DOWNLOAD` -> **Keep**.
  - `7446237288` (`Android navigation`, owner `customers/1419337943`): `HIDDEN`, `primary=True`, `PAGE_VIEW` -> **Optional: enable as Secondary (`primary=False`, `ENGAGEMENT`)**.

### Network Split (`2025-10-01` – `2026-12-16`)
- **Bikes - Android ACi:** `CONTENT` **\$302.38 (`98.4%`, `7,619` impr, `471` clicks, `101.0` conv)** | `YOUTUBE` **\$4.79 (`1.56%`, `360` impr, `8` clicks, `3.0` conv)** | `SEARCH` **\$0.19 (`0.06%`, `206` impr, `2` clicks, `0.0` conv)**.
- **Bikes - iOS ACi:** `CONTENT` **\$113.46 (`68.2%`, `10,945` impr, `283` clicks, `3.0` conv)** | `YOUTUBE` **\$52.47 (`31.5%`, `6,906` impr, `33` clicks, `2.0` conv)** | `SEARCH` **\$0.50 (`0.30%`, `27` impr, `1` click, `1.0` conv)**.

### Creative Asset Highlights & Problems
- **Car-driver bait headline (`P0.5`):** `"Find Free Parking Near You"` (`Bikes - Android ACi`, `BEST` label, `1,729` impr, `86` clicks, **\$53.82**, `22.0` conv) lacks `"Bike"`, inviting NYC drivers and driving Play uninstalls.
- **Developer-placeholder copy (`P0.5`):** `"My App Allows Users to Find Free Bike Parking Spots in NYC on the Map"` (`BEST`, `1,384` impr, `91` clicks, **\$57.61**) and `"aaa"` (`358208972276`, enabled on removed/paused `ACi #2`).
- **Best Android copy:** `"Find Free Bike Parking Spots in NYC on the Map"` (`BEST`, `1,427` impr, `118` clk, \$74.05, `32.0` conv) and `"Find Bike Parking Fast"` (`GOOD`, `1,189` impr, `98` clk, \$57.49, `29.0` conv).
- **YouTube assets:** `BikeSpot 12s video` (`lwrpo6OTy18`: Android \$15.40 / `8.0` conv, iOS \$52.77 / `2.0` conv), whereas newer `bikespot ads 15s landscape 16x9` (`gyu01lUqfII`) had `8` impr and `30s` (`n_X4taoQ26A`) had `0` impr — **missing `9:16` vertical Shorts creative**.

---

## 3. App Stores, Vitals & GeoJSON Inventory (`com.visokolov.bikespotnyc`)

- **Google Play Console:**
  - **Tracks:** `production` & `internal` both `completed` on **`1.1.4` (`versionCode 13`)**.
  - **Listing (`en-US`):** Title `BikeSpot NYC`; short description `Bike parking spots map for NYC`; `0` customer reviews.
  - **GCS (`pubsite_prod_9104772255134976555`):** Apr–Dec 2026 Store listing CVR `27.4%` (`65/237`), Mar–Dec `91` user installs vs `87` uninstalls, `56` active devices (`2026-12-10`).
  - **Error Issues (`2026-11-15`–`2026-12-13`):** Issue `8203ec8bad9acbe75ab617fe5af2ef78` (`java.lang.NoSuchFieldException` at `com.google.protobuf.MessageSchema.reflectField`, Firebase Perf on `versionCode 12` `1.1.3`) recorded `6` reports / `3` users in the 30d window (`18` / `9` all-time through `2026-12-12`), fixed in `1.1.4+13` via ProGuard keep rules. `list_anomalies` = empty.
- **App Store Connect (`6753570808`):**
  - **Live Version:** **`1.1.3`** (`READY_FOR_SALE`, created `2026-10-16`; `9` builds total; CI only builds Android).
  - **Listing (`en-US`):** Subtitle `Find bike parking in NYC`; keywords `bike, bicycle, parking, nyc, new york, new york city, racks, rack, parking spot`; `0` written reviews; `analyticsReportRequests` empty (`[]`).
- **NYC DOT GeoJSON (`assets/spots.geojson`):**
  - **`36,812` total spots** (`837` Bike Corrals + `35,975` street racks including `13,895` Large Hoop, `13,613` Small Hoop, `6,842` U Rack, `1,196` Wave Rack, plus minor variants).
- **Unused fields already in GeoJSON (`lib/parking_spot.dart` ignores them):** `ifoaddress`, `onstreet`, `fromstreet`, `tostreet`, `side_of_st`, `ntaname`, `boroname`, `program`, `date_inst`.

---

## 4. Post-P0 Live Applied Changes (`2026-12-16`)

### Google Ads (`customer_id: 9831047929` under MCC `1419337943`)
- **Conversion Goals (`P0.1` / `P0.2` applied & read-back verified):**
  - `customers/9831047929/conversionActions/7328798332` (`Install`, `GOOGLE_PLAY_DOWNLOAD`): `primary_for_goal = False` (leaving `7341254314` `Android First open` as sole Android Primary).
  - `customers/9831047929/conversionActions/7375421216` (`iOS session_start`): `primary_for_goal = False`, `category = PAGE_VIEW`.
  - `customers/1419337943/conversionActions/7446051533` (`iOS navigation`): `primary_for_goal = False`, `category = ENGAGEMENT`.
  - `customers/1419337943/conversionActions/7446237288` (`Android navigation`): `status = ENABLED`, `primary_for_goal = False`, `category = ENGAGEMENT` (leaving `7375421225` `iOS First open` as sole iOS Primary).
- **Uploaded YouTube Unlisted 15s Videos (`YouTubeVideoUploadService` -> `AssetService`):**
  - Vertical `9:16` (`bikespot_ads_15s_vertical_9x16.mp4`): upload `customers/9831047929/youTubeVideoUploads/7846024501`, YouTube ID `loXXeEhYFV0` (`https://www.youtube.com/watch?v=loXXeEhYFV0`), Asset `customers/9831047929/assets/449059855750`.
  - Square `1:1` (`bikespot_ads_15s_square_1x1.mp4`): upload `customers/9831047929/youTubeVideoUploads/7846026934`, YouTube ID `ZvuLTGL-SEY` (`https://www.youtube.com/watch?v=ZvuLTGL-SEY`), Asset `customers/9831047929/assets/449059863658`.
- **Real BikeSpotNYC App Screenshot `IMAGE` Assets (`9831047929`):**
  - `BikeSpotNYC Real Map 1080x1080` (`448958167019`), `BikeSpotNYC Real Map 1080x1350` (`449129096307`), `BikeSpotNYC Real Details 1080x1350` (`449059342321`), `BikeSpotNYC Real Details 1080x1080` (`449059335268`), `BikeSpotNYC Real Composite 1200x628` (`449059342333`).
- **Campaign Creatives Read-Back Verified:**
  - `23082239735` (`Bikes - Android ACi`, `ENABLED`, `$50/d` priority) / `Ad 777198163911`: `5` headlines (`36,800+ Free NYC Bike Racks`, `NYC Bike Rack & Corral Map`), `5` descriptions (`Map 36,800+ NYC DOT bike racks & corrals with rack photos and 1-tap cycling directions.`), `20` images preserved, `5` YouTube videos (`lwrpo6OTy18`, `n_X4taoQ26A`, `gyu01lUqfII`, `loXXeEhYFV0`, `ZvuLTGL-SEY`).
  - `23244581198` (`Bikes - iOS ACi`, `ENABLED`, `$100/d` priority):
    - `Ad group 1` (`191273649751` / `Ad 783320437808`): all `5` original headlines preserved untouched; `5` descriptions (`3` kept + `2` new approved; `"Preview real rack photos..."` omitted); `15` images (`7` `LOW` AI images removed, `10` kept + `5` new real app screenshots); `4` YouTube videos (`lwrpo6OTy18`, `gyu01lUqfII`, `loXXeEhYFV0`, `ZvuLTGL-SEY`).
    - New `Ad group 2 - Cyclist Rack Copy` (`206495085241` / `Ad 834890720302`, `ENABLED`): `5` headlines (`Find NYC Bike Racks Fast`, `Lock Your Bike Near Any Block`, `36,800+ Free NYC Bike Racks`, `Free NYC Bike Parking App`, `Find NYC Bike Parking Racks`), same `5` descriptions, `15` clean images, and `4` YouTube videos.
  - `23847787387` (`Bikes - Android ACi #2`, `PAUSED`, `PRESENCE_OR_INTEREST` untouched) / `Ad 808657324273`: mismatched Fruttify video `89089628849` (`fAmdDjuyMu0`) removed; `youtube_videos = [295830388065]`.
- **Parked / Dropped Decisions (`2026-12-16`):**
  - Account `EXPANDED_INVENTORY`, sensitive content labels, `Games` app-category exclusions (`MKT-P0-1/2`), and `23847787387` `PRESENCE_OR_INTEREST` geo setting left untouched per user instruction.
  - `google-ads` API & BigQuery hide ACi placement metrics (`group_placement_view` rows in `9831047929` are from non-BikeSpot campaigns); no account-wide placements excluded.
  - `MKT-P0-4` (SKAdNetwork check) dropped; user plans to migrate SKAN ownership to AppsFlyer in `P2.9`.

### GA4 (`properties/507306449`)
- **MCP Auth (`401`) Resolved:** Restarted stale `analytics-mcp` daemon (running since `Dec 14 08:20` prior to `Dec 15` `mcp_config.json` `GOOGLE_APPLICATION_CREDENTIALS` update); `list_key_events` verified live.
- **Key Events Cleanup (`MKT-P0-3` — `Done 2026-12-16`):** After `Editor` role grant on `properties/507306449`, deleted all `7` unused template Key Events (`12290419702` `session_start`, `12290419697` `add_to_wishlist`, `12290419698` `add_to_cart`, `12290419699` `begin_checkout`, `12290419700` `view_item`, `12290419701` `view_item_list`, `12290419703` `view_search_results`) via `AnalyticsAdminServiceClient.delete_key_event` and verified via `google-analytics` MCP `list_key_events` that `6` Key Events remain (`navigation` `13260137438` + `5` non-deletable defaults).
