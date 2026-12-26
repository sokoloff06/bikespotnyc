# Feature Spec: AppsFlyer OneLink Deep Linking & Secondary Google Ads Attribution

- **Slug:** `appsflyer-attribution`
- **Roadmap IDs:** `P2.9` (`DEV-P2-8` & `MKT-P2-2`)
- **Owner / Strategist:** `product-strategist` & `growth-analyst`
- **Status:** `Draft` *(Sequenced in `Next` / `P2` after `DEV-P0-1`, `DEV-P0-2`, `P0.1`/`P0.2`, and `MKT-P0-3`)*
- **Target Module(s):** `lib/core/analytics/analytics_service.dart`, `lib/features/deep_linking/` *(optional OneLink router)*, `ios/Runner/AppDelegate.swift`, `ios/Runner/Info.plist`, `ios/Runner/AppsFlyerLibConfig.plist`, `android/app/build.gradle.kts`, `android/app/proguard-rules.pro`, `pubspec.yaml`

---

## 1. Problem, Evidence & ROI / Pricing Tier Analysis

- **User & Growth Problem:**
  1. **Organic & Referral Link Fragmentation (Primary Driver):** `DEV-P1-1` ("Share with a Cyclist"), organic `r/NYCbike` community sharing, and physical NYC bike-shop / corral QR codes lack a single cross-platform URL that routes iOS cyclists to App Store (`6753570808`), Android cyclists to Google Play (`com.visokolov.bikespotnyc`), and supports deferred deep-linking straight to a specific `site_id` rack after install.
  2. **Optional Secondary Cohort Cross-Check for Google Ads (`$1/day` Cap):** BikeSpotNYC promotes **exclusively in Google Ads** (`9831047929` `[DaD]sokolovv`, `$1.00/day` actual spend cap, campaign budgets acting as relative algorithmic priority weights, active campaigns `23082239735` & `23244581198` never stopped). While Firebase + `GoogleAdsOnDeviceConversion` (`DEV-P0-1`) remain the primary `$0` Google Ads bidding loop, AppsFlyer can observe Google Ads SRN attribution as a Secondary-only sink alongside OneLink referrals.

- **Baseline Scale & Pricing Tier Justification (`2026-12-16` Snapshot):**
  - **Current Volume:** All-time paid spend is **`$473.77`** (`$307.35` Android / `$166.42` iOS), with a **`$1.00/day` Google Ads account cap** (**`$35.87`/30d** recent spend: `$25.83` Android + `$10.04` iOS) and **`24` new installs/30d** (`8` iOS `first_open` + `16` Android `first_open`, or `~288` installs/year; `591` all-time).
  - **Applicable AppsFlyer Plan:** **AppsFlyer Zero Plan + Welcome Package**:
    - **Organic installs & owned-media OneLink short links / QR codes:** `$0` forever on the Zero plan (unlimited organic installs).
    - **Non-organic (paid) Google Ads SRN installs:** Covered by AppsFlyer's **12,000 free non-organic conversions Welcome Package** during the first **12 months**. At BikeSpotNYC's current `~24` total installs/month (`<300`/yr, or `<1,500`/yr even at 5x growth), Year-1 Secondary Google Ads attribution costs **`$0`**.
    - **Post-Year-1 Cost Guardrail:** After the 12-month Welcome Package expires, keeping paid Google Ads SRN attribution or branded OneLink domains enabled requires transitioning to the pay-as-you-go **Growth Plan** (`~$0.07` per non-organic conversion — `<$1.50/mo` at `$1/day` Google Ads volume). If Secondary Google Ads attribution does not add incremental value beyond Firebase + GA4 by Month 11, disable paid Google Ads SRN linking and downgrade to **Zero** (owned-media OneLink only at `$0` forever) or remove the SDK before billing starts.
  - **Why `Next` (`P2.9`) Instead of `Now` (`P0`):** Our existing `$0` stack (`FirebaseAnalytics` + `GoogleAdsOnDeviceConversion` `3.8.0`) already unblocks `P0` Google Ads conversion cleanup (`P0.1`/`P0.2`) and iOS ODM linker repair (`DEV-P0-1`), improving iOS Google Ads signal quality without stopping active campaigns and with explicit user verification for every Ads change. AppsFlyer lands **after** `DEV-P0-1` (Xcode linker flags) and `DEV-P0-2` (`lib/core/analytics/analytics_service.dart` multi-sink extraction) so it plugs cleanly into a single analytics facade without merge collisions.

---

## 2. User Experience, ATT Sequencing, OneLink & Privacy Disclosures

- **Happy Path (Cold Start & Permission Sequencing on iOS):**
  1. App launches and renders the NYC rack map immediately (`DEV-P0-3` offline-first `assets/spots.geojson` fallback) without blocking `runApp()` on network or analytics initialization.
  2. `AnalyticsService.initialize()` configures `AppsFlyerSdk.instance` (SDK v7) with `setDisableSKAdNetwork(true)` (see Section 4.1), registers the session-ready listener gated on ATT completion (with a `60s` fallback timeout), and calls `init(devKey: ..., appId: '6753570808')`.
  3. `ParkingMapScreen` runs its normal `Geolocator` foreground location check/prompt first (`NSLocationWhenInUseUsageDescription`).
  4. In `_setupLocation()`'s `finally` block — **never concurrently with the Location system alert** (which puts the `UIScene` into `.inactive` and causes iOS 15+ to silently drop `ATTrackingManager` prompts) — `AnalyticsService.requestAttIfNeeded()` invokes the first-party native `FlutterMethodChannel` (`com.visokolov.bikespotnyc/att`) once `UIApplication.shared.applicationState == .active`:
     - **System ATT Copy (`NSUserTrackingUsageDescription`):** *"I'm an individual developer maintaining BikeSpot NYC for free — allowing tracking helps me see how people discover the app and help spread it if it is useful."*
  5. As soon as ATT resolves (or immediately on Android and on subsequent iOS launches where `status != .notDetermined`), the ATT gate completes and `AppsFlyerSdk.instance.start()` fires.

- **Platform Behavior:**
  - **iOS (`Cupertino`):** Uses only Apple's single native `ATTrackingManager` system dialog (no custom pre-prompt modal that could add tap friction or risk App Store Review Guideline `5.1.2(i)` rejection). Can be remotely bypassed via compile-time/Remote Config flag (`ENABLE_IOS_ATT`, default `true`) if relying strictly on owned-media OneLink + Firebase SKAdNetwork.
  - **Android (`Material`):** No ATT prompt exists on Android; `_attGate` completes synchronously during `initialize()`, and `AppsFlyerSdk.instance.start()` fires as soon as `registerSessionReadyListener` triggers.
  - **OneLink Deep Linking (Optional / Phase 1b):** When a user opens a OneLink (`https://bikespotnyc.onelink.me/...` with `deep_link_value = <site_id>`, e.g., `S.0032922`) either with the app installed (direct deep link) or after installing from the store (deferred deep link), `registerDeepLinkListener` emits a typed `DeepLinkTarget` into the shared `DeepLinkRouter` defined in [native-deep-linking.md](./native-deep-linking.md) (resolving the matching `ParkingSpot`, flying the Mapbox camera to its coordinates, and opening `SpotDetailsSheet`) — coexisting alongside native `bikespotnyc://`, `geo:`, and `https://bikespot.visokolov.com/...` (secondary `bikespot-nyc.web.app`) links without conflict.

- **Edge Cases & Offline Behavior:**
  - **User Rejects ATT ("Ask App Not to Track") or Tracking Restricted in iOS Settings:** `ATTrackingManager` immediately returns `.denied` (`2`) or `.restricted` (`1`). `_attGate` releases immediately and `AppsFlyerSdk.instance.start()` **still fires** (IDFA is zeroed; attribution proceeds via OneLink probabilistic/first-party parameters, Google Ads SRN modeling where permitted, and Firebase's SKAdNetwork postback).
  - **ATT Dialog Suppressed or Left Unanswered:** Native Swift retries checking `UIApplication.shared.applicationState == .active` up to `10 x 0.3s` (`3.0s` max); if the scene remains inactive (e.g., user backgrounded the app), Swift returns `.notDetermined` (`0`) immediately rather than hanging. On the Dart side, `_attGate.future.timeout(const Duration(seconds: 60), onTimeout: () {})` replicates AppsFlyer v6's removed `waitForATTUserAuthorization(60)` timer so `start()` is **100% guaranteed** to fire within 60 seconds.
  - **Missing `APPSFLYER_DEV_KEY` (Local Contributor / Test Run) or Offline Startup:** If `APPSFLYER_DEV_KEY` is empty, `AnalyticsService` logs a single `debugPrint` and skips AppsFlyer calls while keeping `FirebaseAnalytics` active. All `init()`, `start()`, and `logEvent()` calls are wrapped in `try/catch` (recording non-fatal errors to `FirebaseCrashlytics`) so attribution issues can never crash or freeze the UI.

- **Mandatory Store Privacy & Policy Updates (Blockers Before Promoting Binary):**
  - **App Store Connect -> App Privacy:** Declare **Device ID** (IDFA/IDFV), **Advertising Data**, and **Product Interaction** collected for **Third-Party Advertising / Developer's Advertising or Marketing**, and mark **Device ID** + **Advertising Data** as **Used for Tracking**. *(App Store Review rejects any binary containing `NSUserTrackingUsageDescription` / `ATTrackingManager` if "Used for Tracking" is not declared in App Privacy.)*
  - **Google Play Console -> Data Safety:** `appsflyer_sdk` merges `com.google.android.gms.permission.AD_ID` into the Android manifest. Before promoting an `.aab` with `appsflyer_sdk` to `internal` or `production`, update Play Data Safety to declare **Device or other IDs** + **App activity (App interactions)** as collected and shared (encrypted in transit) for **Analytics** and **Advertising or marketing**.
  - **Public Privacy Policy URL:** Update BikeSpotNYC's published Privacy Policy to list AppsFlyer as an attribution/analytics processor alongside Google Firebase and Mapbox.

- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - This feature introduces no custom Flutter UI widgets when using the native system ATT alert. If OneLink opens `ParkingSpotDetails`, existing sheet/screen controls must preserve `>=44x44` pt (iOS) / `>=48x48` dp (Android) tap targets, semantic labels, and dynamic text scaling.

---

## 3. Architecture, Pure-SPM / Android Build & File Boundaries

### 3.1 Pure Swift Package Manager (SPM) & Xcode Linker Reconciliation (`83ec4e1` + `DEV-P0-1`)
- **Verified Native SPM Support:** Commit `83ec4e1` removed `ios/Podfile` and migrated iOS exclusively to Flutter's Swift Package Manager integration (`FlutterGeneratedPluginSwiftPackage` in `ios/Runner.xcodeproj/project.pbxproj`). `appsflyer_sdk: ^7.0.2+2` natively includes `ios/appsflyer_sdk/Package.swift` for Core iOS attribution — **no CocoaPods fallback is required** (CocoaPods is only required for AppsFlyer's IAP `PurchaseConnector`, which BikeSpotNYC does not use).
- **Mandatory `pubspec.yaml` SPM Lock:** Machine-local `.flutter-plugins-dependencies` can otherwise default `swift_package_manager_enabled.ios` to `false` and generate an empty `Package.swift`. Add `flutter: config: enable-swift-package-manager: true` to `pubspec.yaml` so local macOS, Xcode Cloud, and CI always resolve `AppsFlyerLib` via SwiftPM.
- **First-Party Swift `ATTrackingManager` (Zero 3rd-Party ATT Plugin) & `AdSupport`:** Do **not** add the community `app_tracking_transparency` pub package (not maintained by the Flutter team). Instead, import Apple's built-in system framework `AppTrackingTransparency` directly in `ios/Runner/AppDelegate.swift` (and link `AdSupport` alongside the ATT flow in `P2.9`, resolving `[I-ACS044002]` without triggering App Store Guideline `5.1.2`) and expose `"requestTrackingIfNeeded"` over a `FlutterMethodChannel("com.visokolov.bikespotnyc/att")` registered on `engineBridge.applicationRegistrar.messenger()` inside `didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge)` (compatible with BikeSpotNYC's `UIScene` / `FlutterSceneDelegate` lifecycle). Keep `FIREBASE_ANALYTICS_WITHOUT_ADID` unset so `GoogleAdsOnDeviceConversion` continues powering Firebase `First open` ODM.
- **Linker Flags (`OTHER_LDFLAGS`) Coordination with `DEV-P0-1`:** `DEV-P0-1` updated `OTHER_LDFLAGS` in `ios/Runner.xcodeproj/project.pbxproj` (`Profile` L416, `Debug` L600, `Release` L627) to `("$(inherited)", "-ObjC", "-lc++")`. Keep this exact tuple: `"$(inherited)"` propagates SwiftPM linker inputs from `FlutterGeneratedPluginSwiftPackage` (including `AppsFlyerLib` and its required system frameworks), `"-ObjC"` preserves Objective-C categories in static archives, and `"-lc++"` keeps `GoogleAdsOnDeviceConversion` (`3.8.0`) linked.

### 3.2 Android AGP `9.0.1`, JDK `17` & R8 ProGuard Requirements
- **Java / Kotlin `17` Alignment:** `appsflyer_sdk: ^7.0.2+2` (native SDK v7 / Kotlin 2.0 metadata) requires JDK `17` bytecode. Update `compileOptions` (`sourceCompatibility` / `targetCompatibility`) and `kotlin.compilerOptions.jvmTarget` in `android/app/build.gradle.kts` from `11` to `17` (matching `.github/workflows/android_build.yml`, which already provisions Zulu JDK `17`). Do **not** manually pin `com.appsflyer:af-android-sdk` in Gradle (`appsflyer_sdk` v7 manages its BOM/RPC bridge transitively).
- **AGP `9.0.1` Subproject Check:** During `flutter build apk` / `appbundle`, verify whether `appsflyer_sdk` requires `project.pluginManager.apply("org.jetbrains.kotlin.android")` in `android/build.gradle.kts` (alongside `mapbox_maps_flutter_mobile` on lines 23–25).
- **R8 Keep Rules (`android/app/proguard-rules.pro`):** Append official AppsFlyer R8 rules below the existing Protobuf `GeneratedMessageLite` rule so release `.aab` shrinking never strips AppsFlyer or Kotlin reflection metadata:
  ```proguard
  # AppsFlyer SDK R8 / ProGuard Rules
  -keep class com.appsflyer.** { *; }
  -keep class kotlin.jvm.internal.** { *; }
  -dontwarn com.appsflyer.**
  ```

### 3.3 Secret Injection (`api_keys.json` & CI — Never Committed)
- **Local Runs:** Store `"APPSFLYER_DEV_KEY": "<YOUR_APPSFLYER_DEV_KEY>"` inside gitignored `api_keys.json` alongside `MAPBOX_ACCESS_TOKEN`. Read in Dart strictly via `const String.fromEnvironment('APPSFLYER_DEV_KEY')` with **no hardcoded DevKey fallback** in committed source code. Apple App ID `'6753570808'` is a public App Store identifier (passed as numeric digits `'6753570808'` **without** the `'id'` prefix in AppsFlyer SDK v7, overridable via `String.fromEnvironment('APPSFLYER_IOS_APP_ID', defaultValue: '6753570808')`).
- **CI Secrets:**
  - **Android GitHub Actions (`.github/workflows/android_build.yml`):** Already passes `--dart-define-from-file=${{ steps.decode_api_keys.outputs.api-keys-path }}`; refresh repository secret `API_KEYS_JSON_BASE64` from the updated local `api_keys.json` (`base64 -i api_keys.json | pbcopy`).
  - **iOS Xcode / Xcode Cloud:** Pass `--dart-define-from-file=api_keys.json` (local archive) or `--dart-define=APPSFLYER_DEV_KEY=$APPSFLYER_DEV_KEY` via Xcode Cloud secret environment variables.

### 3.4 Exact File Boundaries (Requires `DEV-P0-1` & `DEV-P0-2` Landed First)
- **Create:**
  - `ios/Runner/AppsFlyerLibConfig.plist` *(sets `disable_skadnetwork = true` before native SDK load; see Section 4.1)*
  - `test/core/analytics_service_appsflyer_test.dart` *(unit tests for `AnalyticsService` ATT gate, missing-key no-op, `60s` timeout fallback, and dual event dispatch)*
- **Modify:**
  - `pubspec.yaml` *(add `appsflyer_sdk: ^7.0.2+2`, `flutter.config.enable-swift-package-manager: true`, and bump `+N` build number when releasing)*
  - `lib/core/analytics/analytics_service.dart` *(created in `DEV-P0-2`; add an `AppsFlyerAnalyticsSink implements AnalyticsSink`, ATT `MethodChannel` gate, OneLink listener hook, and dual `logEvent` forwarding)*
  - `ios/Runner/AppDelegate.swift` *(add `AppTrackingTransparency` `FlutterMethodChannel` on `engineBridge.applicationRegistrar.messenger()`)*
  - `ios/Runner/Info.plist` *(add `NSUserTrackingUsageDescription`, and atomically set `<key>GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED</key><false/>` if migrating SKAdNetwork to AppsFlyer — see Section 4.1)*
  - `android/app/build.gradle.kts` *(upgrade Java/Kotlin target `11` -> `17`)*
  - `android/build.gradle.kts` *(only if `appsflyer_sdk` subproject needs `org.jetbrains.kotlin.android` under AGP 9)*
  - `android/app/proguard-rules.pro` *(append AppsFlyer R8 keep rules)*
- **Coexistence Prerequisites from [native-deep-linking.md](./native-deep-linking.md):**
  - Keep `FlutterDeepLinkingEnabled = false` in `ios/Runner/Info.plist` and `flutter_deeplinking_enabled = false` in `android/app/src/main/AndroidManifest.xml` so Flutter does not hijack incoming Universal/App Links or OneLink URIs.
  - Use host-based dispatch in `ios/Runner/SceneDelegate.swift` (`*.onelink.me` -> `AppsFlyerLib.shared().continue(userActivity, restorationHandler: nil)`, skipping native `DeepLinkBridge`), and keep `setIntent(intent)` in `MainActivity.kt` while skipping `*.onelink.me` on the native channel so both native links and OneLink emit cleanly into one shared Dart `DeepLinkRouter` (`2s` dedupe).
- **Do Not Touch (Conflict Guard):**
  - Do **not** import `package:appsflyer_sdk/appsflyer_sdk.dart` in `lib/features/map/parking_map_screen.dart`, `lib/features/spot_details/parking_spot_details.dart`, `lib/features/spot_details/widgets/adaptive_details_body.dart`, or any `lib/features/**` UI widget.
  - Never invoke analytics or SDK configuration inside any `Widget.build()` method (`DEV-P0-2` moved `parking_details` logging to `_navigateToDetails` tap and `MapboxOptions.setAccessToken` to `initState()`).

---

## 4. Analytics, SKAdNetwork Single-Owner & Google Ads Postback Rules

### 4.1 Single SKAdNetwork Owner on iOS (Preventing Conflict with `DEV-P0-1`)
> **Hard Platform Rule:** Only **one** SDK in an iOS app may call Apple's `SKAdNetwork` conversion-value APIs (`updatePostbackConversionValue`). Having both `FirebaseAnalytics` (`GoogleAppMeasurement`) and `AppsFlyerLib` update SKAdNetwork corrupts postback conversion values and lock windows.

- **Single-Owner Transfer Strategy (`2026-12-16` User Decision — Migrating SKAN to AppsFlyer in `P2.9`):**
  - While `1.2.0` (`DEV-P0-1`) ships with `FirebaseAnalytics` (`GoogleAppMeasurement`) as SKAdNetwork owner (`MKT-P0-4` GA4 SKAN schema verification dropped per `2026-12-16` user decision), AppsFlyer SKAN Conversion Studio will assume **sole SKAdNetwork ownership** when `P2.9` ships — executed atomically in that single iOS release:
    1. Set `<key>GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED</key><false/>` in `ios/Runner/Info.plist` so Firebase stops registering/updating `SKAdNetwork`.
    2. Set `disable_skadnetwork` = `false` in `AppsFlyerLibConfig.plist` (or omit) and `setDisableSKAdNetwork(false)`, configuring AppsFlyer SKAN Conversion Studio (`1 = install`, `2 = navigation`).
    3. **Never** ship a build where both Firebase and AppsFlyer enable `SKAdNetwork` simultaneously.
  - *(Fallback option: if keeping AppsFlyer strictly on Zero plan for owned-media OneLink without AppsFlyer SKAN, leave `GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED` at `YES` and keep `disable_skadnetwork = true` + `setDisableSKAdNetwork(true)` before `init()`/`start()`.)*

### 4.2 Zero Double-Counting in Google Ads (`9831047929` / MCC `1419337943`)
- `P0.1` and `P0.2` establish Firebase `First open` as the **sole Primary `DOWNLOAD` conversion actions** in Google Ads:
  - Android Primary: `customers/1419337943/conversionActions/7341254314` (`Android First open`)
  - iOS Primary: `customers/1419337943/conversionActions/7375421225` (`iOS First open`)
- **Mandatory Postback Rules:**
  1. **Keep AppsFlyer Google Ads Postbacks Off or `Secondary` (`primary_for_goal = false`):** If linking Google Ads in AppsFlyer via a Google Ads Link ID for Secondary cohort reporting, any imported `THIRD_PARTY_APP_ANALYTICS_*` AppsFlyer actions (`first_open`, `navigation`, `parking_details`) **must** have `primary_for_goal = false` and accurate non-`PURCHASE` categories (`DOWNLOAD` for install, `ENGAGEMENT` for `navigation` / `parking_details`).
  2. **Atomic Cutover & Explicit User Verification Requirement:** Never promote an AppsFlyer conversion action to `Primary` in `9831047929` or `1419337943` without first verifying `>=14` days of `<10%` count discrepancy against Firebase `First open`, executing a single `validate_only=True` dry-run (`bikespot-ads-ops`) that demotes the corresponding Firebase action (`primary_for_goal: true -> false`) in the same mutation batch, **and** obtaining explicit user verification before applying.

### 4.3 Canonical Event & Attribution Mapping (`lib/core/analytics/analytics_service.dart`)

| Canonical Event | Trigger Moment (Never Inside `build()`) | Parameters | Firebase / GA4 (`507306449`) | AppsFlyer (`AppsFlyerSdk.instance`) | Google Ads (`9831047929` / `1419337943`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Install / Session Launch** | `AppsFlyerSdk.instance.start()` after ATT gate resolves (or `60s` timeout) | Automatic SDK device / OneLink metadata | Automatic `first_open` / `session_start` *(unmark `session_start` as Key Event)* | Automatic install & launch session (`start()`) | **Firebase `First open` = Sole Primary `DOWNLOAD`** (`7341254314` Android, `7375421225` iOS); AppsFlyer = Off or `Secondary` |
| `parking_details` | User taps a single rack marker in `_navigateToDetails(ParkingSpot)` (`DEV-P0-2`) | `borough`, `site_id`, `rack_type` | `logEvent(name: 'parking_details', ...)` *(Non-Key Event until `DEV-P0-2` lands)* | `logEvent('parking_details', eventValues: ...)` | Do not import (or `Secondary` `PAGE_VIEW` only) |
| `navigation` | User taps **Navigate** in `_showMapSelection` | `borough`, `site_id`, `rack_type` | `logEvent(name: 'navigation', ...)` (**GA4 Key Event** `13260137438`) | `logEvent('navigation', eventValues: ...)` *(Core cohort quality KPI for OneLink referrals & Secondary Google Ads reporting)* | `Secondary` `ENGAGEMENT` (`7446051533` iOS, `7446237288` Android) until volume `>=15`/30d |
| `onelink_deep_link` *(when OneLink enabled)* | `registerDeepLinkListener` callback resolves `deep_link_value` (`site_id`) | `site_id`, `media_source`, `campaign`, `is_deferred` | `logEvent(name: 'onelink_deep_link', ...)` (Non-Key Event) | Native OneLink attribution (`onDeepLinking`) | Not imported |

---

## 5. Verification Plan

### Developer Checks (in isolated `feature/appsflyer-sdk` worktree)
- [x] Prerequisite checks confirmed: `DEV-P0-1` (`OTHER_LDFLAGS` + end-to-end `_psmvalue_gads` Simulator verification) and `DEV-P0-2` (`lib/core/analytics/analytics_service.dart` + zero `build()` analytics calls) are merged on `develop`.
- [ ] `flutter pub get` with `enable-swift-package-manager: true` populates `appsflyer_sdk` inside `ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift` with zero `Podfile` created.
- [ ] `flutter analyze` passes with zero errors or warnings, and `grep -rn "appsflyer_sdk" lib/` returns **only** `lib/core/analytics/analytics_service.dart`.
- [ ] `flutter test` passes, including unit tests covering: (a) missing `APPSFLYER_DEV_KEY` safe no-op, (b) ATT `.authorized`, `.denied`, and `.restricted` immediate gate release, (c) ATT timeout fallback releasing `start()`, and (d) accessibility guideline checks (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`).
- [ ] Verified by `flutter_a11y_agent` review (if any OneLink deep-link UI feedback/toast is added).
- [ ] `flutter build ios --simulator --debug --dart-define-from-file=api_keys.json` compiles `AppDelegate.swift` (`ATTrackingManager`) and links `AppsFlyerLib` + `GoogleAdsOnDeviceConversion` (`ODCConversionManager` symbol check from `DEV-P0-1`) cleanly.
- [ ] `flutter build appbundle --release --dart-define-from-file=api_keys.json` succeeds under AGP `9.0.1` / JDK `17` / R8 with `proguard-rules.pro` preserving both Protobuf `GeneratedMessageLite` fields and `com.appsflyer.**`.
- [ ] Confirm `git status` leaves `api_keys.json` untracked/ignored and zero DevKey literals appear in `git diff`.

### Marketer & Release Readiness Checks (`growth-analyst`)
- [ ] App Store Connect **App Privacy** labels ("Used for Tracking" on Device ID / Advertising Data), Google Play **Data Safety** (`AD_ID` / Device IDs), and the public Privacy Policy URL are updated **before** submitting builds to store review.
- [ ] Xcode console / `--level debug` OSLog verification (`-FIRDebugEnabled` + AppsFlyer debug mode): Location prompt displays first -> native iOS ATT prompt displays friendly indie-developer message after Location closes -> `AppsFlyer` logs HTTP `200` launch & `navigation` event -> Firebase ODM (`_psmvalue_gads`) continues functioning -> single-owner `SKAdNetwork` flag verified (`GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED = false` if AppsFlyer owns SKAN, or `disable_skadnetwork = true` if Firebase keeps SKAN).
- [ ] Run `search_search` via `google-ads` MCP on `customer_id: "9831047929"` to verify **only one** `Primary` (`primary_for_goal = true`) `DOWNLOAD` conversion exists per platform (`7341254314` Android `First open`, `7375421225` iOS `First open`) and zero AppsFlyer actions are marked `Primary` or `PURCHASE`.
