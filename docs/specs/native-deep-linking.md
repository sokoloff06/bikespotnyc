# Feature Spec: Simple Native Deep Linking (Universal Links, App Links & Custom Scheme Router)

- **Slug:** `native-deep-linking`
- **Roadmap ID:** `P2.10` (`DEV-P2-9`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Ready for Dev` *(Complements Wave 3 `DEV-P2-3` and establishes the shared router + native coexistence contract ahead of `P2.9` AppsFlyer OneLink)*
- **Target Module(s):** `lib/features/deep_linking/`, `lib/core/data/spots_repository.dart`, `lib/core/analytics/analytics_service.dart`, `lib/features/map/parking_map_screen.dart`, `lib/features/spot_details/widgets/spot_details_sheet.dart`, `lib/features/spot_details/parking_spot_details.dart`, `ios/Runner/SceneDelegate.swift`, `ios/Runner/AppDelegate.swift`, `ios/Runner/Info.plist`, `ios/Runner/Runner.entitlements`, `ios/Runner.xcodeproj/project.pbxproj`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/com/visokolov/bikespotnyc/MainActivity.kt`, plus static hosting files in `sokoloff06/bikespotnyc-cloud` (`firebase.json`, `hosting/public/.well-known/*`, `hosting/public/index.html`)

---

## 1. Problem, Current-State Audit & Evidence

- **Current-State Audit (`develop` @ `ba3aa8d`):**
  BikeSpotNYC does **not** yet have a full native deep linking spec or Universal Links / App Links implementation. What currently exists on `develop`:
  - **`DEV-P2-3` ([destination-search.md](./destination-search.md)):** Adds minimal incoming destination handling via `IncomingDestinationBridge` (`MethodChannel('com.visokolov.bikespotnyc/incoming_destination')`) and `SharedDestinationParser` for `bikespotnyc://` (`?lat=&lng=&label=` / `?q=`), `geo:`, and Android `ACTION_SEND` (`text/plain`). All incoming links resolve only to a temporary crimson destination pin.
  - **`P2.9` ([appsflyer-attribution.md](./appsflyer-attribution.md)):** Covers AppsFlyer SDK v7 + OneLink (`bikespotnyc.onelink.me`) + SKAdNetwork transfer + Secondary Google Ads attribution — **not** standalone native deep links.
- **Concrete Gaps Identified:**
  1. **No HTTPS Universal Links (iOS) or App Links (Android):** Custom `bikespotnyc://` URLs are not clickable in many apps/browsers and fail silently when the app is not installed. There is no static `.well-known/apple-app-site-association`, `.well-known/assetlinks.json`, or store-redirect fallback page.
  2. **No `site_id` Rack Deep Links or In-App "Share Spot" CTA:** Cyclists cannot share a direct link to a specific NYC DOT rack or Bike Corral (e.g., `S.0032922`) that opens the app directly to that spot's card.
  3. **iOS `UIScene` (`FlutterSceneDelegate`) & Flutter Opt-Out Gap:** `ios/Runner/Info.plist` configures `FlutterSceneDelegate` without `FlutterDeepLinkingEnabled = false`, and `ios/Runner/AppDelegate.swift` only overrides `UIApplicationDelegate` URL callbacks (`didFinishLaunchingWithOptions` / `application(_:open:options:)`), missing `UIScene` `willConnectTo` / `openURLContexts` / `continue userActivity` callbacks where modern iOS delivers Universal Links and scene URLs.
  4. **Cold-Start Camera Readiness Race:** `ParkingMapScreen.initState()` calls `IncomingDestinationBridge.start()` before `_mapboxMap` is created and before `_onStyleLoaded` finishes `_installSpotsLayersIfNeeded()`. On cold start, `_applyDestination()` sees `_mapboxMap == null` and drops the `flyTo` camera animation.
  5. **No AppsFlyer Coexistence Contract:** Without explicitly disabling Flutter's built-in deep-link handler (`FlutterDeepLinkingEnabled` / `flutter_deeplinking_enabled`), splitting native hosts vs. `*.onelink.me`, and sharing a single Dart router with deduplication, future `P2.9` AppsFlyer integration risks Safari bounce loops or double-handled links.
- **User Problem & Growth Evidence:**
  - Baseline GA4 / Store metrics (`2026-12-16` snapshot): `0` written reviews on both stores, `$1.00/day` capped Google Ads-only paid spend, and low repeat stickiness (`DAU/MAU 1.68%`, `WAU/MAU 8.37%`).
  - Allowing cyclists to send clickable NYC bike rack links in iMessage, WhatsApp, Slack, or `r/NYCbike` unlocks a zero-cost organic referral loop that works **100% offline** for installed users, requires **zero** tracking IDs/ATT prompts, and remains permanently available alongside future AppsFlyer OneLink (`P2.9`).

---

## 2. Canonical URL Schema, User Experience & Acceptance Criteria

### 2.1 Supported Native Routes

Identical path semantics apply across the custom scheme (`bikespotnyc://...`) and HTTPS Universal/App Links (`https://<host>/...`), where default `<host>` is `bikespot.visokolov.com` via `DeepLinkConfig.primaryHost` (with `bikespot-nyc.web.app` as secondary Firebase Hosting origin):

| Route Type | Custom Scheme | HTTPS Universal / App Link | App Behavior |
| :--- | :--- | :--- | :--- |
| **Rack / Corral Spot** | `bikespotnyc://spot/<site_id>` *(also tolerates `?site_id=` or `?id=`, optional `?lat=&lng=` fallback)* | `https://<host>/spot/<site_id>` | Resolves `ParkingSpot` via `SpotsRepository.findSpotBySiteId(siteId)`. If the active `SpotFilter` would hide that spot, resets `_activeFilter` to `SpotFilter.all`. Clears any stale destination pin, flies Mapbox camera to `zoom: 17.5`, highlights the pin, and opens inline `SpotDetailsSheet`. |
| **Map Camera / Filter** | `bikespotnyc://map?lat=<lat>&lng=<lng>&zoom=<z>&filter=<all\|corrals\|racks>` | `https://<host>/map?...` | Switches `SpotFilter` when `filter` is valid and flies camera to validated NYC coordinates (`zoom` clamped to `10.0..19.0`, default `16.5`). |
| **Destination / Search / External Share** *(Wave 3 parity)* | `bikespotnyc://destination?lat=&lng=&label=`, `bikespotnyc://search?q=`, `geo:...`, Android `ACTION_SEND` (`text/plain`) | `https://<host>/destination?...`, `https://<host>/search?q=` | Delegates to `DestinationSearchService.resolveSharedInput()` and `_applyDestination()`, preserving `destination_searched` with `source: 'share_intent'`. |
| **Saved Spots** | `bikespotnyc://saved` | `https://<host>/saved` | Opens `SavedSpotsSheet`. |
| **Root / Empty Path** | `bikespotnyc://` | `https://<host>/` | Opens map normally with no error banner. |

### 2.2 Share Spot UX ("Share a Rack with a Cyclist")
- **Placement:**
  - Add a **Share Spot** secondary button inside `SpotDetailsSheet`'s expanded section alongside **Street View** (preserving collapsed `320x480 @ 2.0x` horizontal width and vertical headroom), and inside standalone `ParkingSpotDetails`.
  - Update the collapsed pull-up handle caption in `SpotDetailsSheet` from `"Pull up for Street View"` to `"Pull up for Street View & Share"`.
- **Share Implementation:**
  - Reuse existing `share_plus` (zero new pub dependencies).
  - Build share text via `SpotShareLinkBuilder`: human street title (`StreetMetadataFormatter.primaryTitle(spot)` + neighborhood/borough) plus canonical URL `https://<host>/spot/<site_id>` (pluggable later if `P2.9` wants OneLink formatting, while keeping native `bikespotnyc://` and `https://<host>/...` links working alongside).
  - Pass iPad `sharePositionOrigin` derived from the tapped button's `RenderBox`.

### 2.3 Platform Behavior
- **iOS (`Cupertino`):**
  - `CupertinoButton` bordered/tinted styling for **Share Spot** (`>=44x44` pt minimum tap target).
  - `ios/Runner/SceneDelegate.swift` subclasses `FlutterSceneDelegate` to intercept Universal Links (`continue userActivity`) and custom URL schemes (`openURLContexts` + `willConnectTo` cold start).
  - `ios/Runner/Info.plist` sets `FlutterDeepLinkingEnabled = false` and points `UISceneDelegateClassName` to `$(PRODUCT_MODULE_NAME).SceneDelegate`.
  - `ios/Runner/Runner.entitlements` declares `com.apple.developer.associated-domains` with `applinks:bikespot.visokolov.com`.
- **Android (`Material`):**
  - `OutlinedButton.icon` styling for **Share Spot** (`>=48x48` dp minimum tap target).
  - `android/app/src/main/AndroidManifest.xml` sets `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />`, preserves `android:launchMode="singleTop"`, preserves existing `ACTION_SEND`, `geo:`, and `bikespotnyc://` intent filters, and adds `<intent-filter android:autoVerify="true">` for `https://bikespot.visokolov.com` scoped to `/spot`, `/map`, `/destination`, `/search`, and `/saved`.

### 2.4 Edge Cases & Offline Behavior
- **100% Offline Resolution:** `spot/<site_id>`, `map`, `saved`, and coordinate links resolve strictly from cached or bundled `bike_spots.geojson` (`assets/spots.geojson`) with zero network calls.
- **Cold-Start Readiness Queue:** `ParkingMapScreen` queues any incoming `DeepLinkTarget` until `_onStyleLoaded` completes `_installSpotsLayersIfNeeded()`, then applies the target and suppresses the default `_nycCenter` fallback camera check so the deep-linked camera position is never overwritten.
- **Stale / Unknown `site_id`:** Show accessible `MapStatusBanner` (*"That bike rack wasn't found in the latest NYC map."*). If optional `?lat=&lng=` query params are valid NYC coordinates, fly the camera there at `zoom: 16.5` as a graceful fallback.
- **Out-of-NYC Coordinates / Malformed Links:** Reject `NaN`, infinite, or out-of-range coordinates (`lat` outside `-90..90`, `lng` outside `-180..180`). If coordinates fall outside the NYC bounding box (`40.4774..40.9176, -74.2591..-73.7002`), display a warning via `MapStatusBanner` instead of flying the camera out of NYC.
- **App Not Installed (HTTPS Web Fallback):** Static `hosting/public/index.html` on Firebase Hosting renders a lightweight BikeSpot NYC landing card with direct links to:
  - App Store: `https://apps.apple.com/us/app/id6753570808`
  - Google Play: `https://play.google.com/store/apps/details?id=com.visokolov.bikespotnyc`
  - Direct scheme button: **Open in BikeSpot NYC** (`bikespotnyc://...` mirroring the requested path/query)
  - *Scope note:* Native Universal Links and Android App Links do **not** provide probabilistic deferred deep linking across store installs — surviving an install from the App Store / Play Store remains the role of `P2.9` AppsFlyer OneLink.

### 2.5 Accessibility Requirements (for `flutter_a11y_agent` review)
- Tap targets: `>=48x48` dp on Android and `>=44x44` pt on iOS for **Share Spot** and the updated pull-up expand handle.
- Semantics: explicit `Semantics(button: true, label: 'Share bike rack at <title>', hint: 'Opens system share sheet with a link to this spot')`.
- Contrast & scaling: WCAG AA `>=4.5:1` contrast in both light and dark modes, and zero overflow/clipping at `320x480` and `480x320` at `2.0x` text scale.
- Error/status announcements: deep-link warnings and unknown-spot messages announced via the existing live-region `MapStatusBanner`.

---

## 3. Coexistence Architecture with Future AppsFlyer OneLink (`P2.9`)

Native deep links and AppsFlyer OneLink are designed to coexist permanently with zero double-routing or SDK coupling:

### 3.1 Routing Ownership Matrix

| Link Type | Example | Native Entry Owner | Dart Handler | Deferred Install Support |
| :--- | :--- | :--- | :--- | :--- |
| **Native Custom Scheme** | `bikespotnyc://spot/S.0032922` | `SceneDelegate` / `AppDelegate` (iOS), `MainActivity` (Android) -> `NativeDeepLinkBridge` | `DeepLinkRouter` | No |
| **OS Map / Share Intents** | `geo:40.7429,-74.0041` / Android `ACTION_SEND` | `SceneDelegate` / `AppDelegate` / `MainActivity` -> `NativeDeepLinkBridge` | `DeepLinkRouter` -> `DestinationSearchService` | No |
| **Native HTTPS Universal / App Links** | `https://bikespot.visokolov.com/spot/S.0032922` *(secondary: `bikespot-nyc.web.app`)* | `SceneDelegate` / `MainActivity` -> `NativeDeepLinkBridge` | `DeepLinkRouter` | No *(web store fallback)* |
| **AppsFlyer OneLink** *(future `P2.9`)* | `https://bikespotnyc.onelink.me/...` | `AppsFlyerLib` (`continue(userActivity)` on iOS; `setIntent` on Android) -> `AppsFlyerDeepLinkAdapter` | `DeepLinkRouter` (`dispatchExternalTarget`) | Yes *(OneLink)* |

### 3.2 Five Non-Negotiable Coexistence Guardrails
1. **Disable Flutter's Built-In Deep Link Handler:** Explicitly set `<key>FlutterDeepLinkingEnabled</key><false/>` in `ios/Runner/Info.plist` and `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />` in `android/app/src/main/AndroidManifest.xml`. This prevents Flutter `3.47+` from hijacking incoming URLs, causing iOS Safari bounce loops, or racing with `appsflyer_sdk`.
2. **Host-Based Native Dispatch Boundary:**
   - **iOS (`SceneDelegate.swift` + `AppDelegate.swift` fallback):** Inspect `url.host?.lowercased()`. Native hosts (`bikespot.visokolov.com`, `bikespot-nyc.web.app` / configured `supportedHosts`) and native schemes (`bikespotnyc`, `geo`) route exclusively to `DeepLinkBridge`. When `P2.9` adds `AppsFlyerLib`, `*.onelink.me` (and any AppsFlyer branded host) forwards **only** to `AppsFlyerLib.shared().continue(userActivity, restorationHandler: nil)` and skips `DeepLinkBridge`.
   - **Android (`MainActivity.kt`):** Keep `setIntent(intent)` inside `onNewIntent(intent)` (required by `appsflyer_sdk`). Forward native schemes/hosts and `ACTION_SEND` payloads to `DeepLinkBridge`, and explicitly skip `*.onelink.me` hosts so `appsflyer_sdk` handles them exclusively.
3. **Single Shared Dart `DeepLinkRouter` & `DeepLinkTarget` Contract:** Both `NativeDeepLinkBridge` and the future `AppsFlyerDeepLinkAdapter` (`P2.9`, inside `lib/core/analytics/analytics_service.dart` or a small adapter) emit typed `DeepLinkTarget` objects into one `DeepLinkRouter`. Zero `appsflyer_sdk` imports ever enter `lib/features/deep_linking/` or `lib/features/map/parking_map_screen.dart`.
4. **Short-Window Deduplication (`2s`):** `DeepLinkRouter` suppresses identical `target.dedupeKey` emissions arriving within `2 seconds` to guard against duplicate delivery across iOS `SceneDelegate` / `AppDelegate` hooks or SDK overlap.
5. **Zero New Privacy / ATT / Store-Review Impact:** Native deep linking introduces zero tracking identifiers, zero third-party attribution SDKs, and zero App Tracking Transparency dependencies, so it can ship independently before or alongside `P2.9`.

---

## 4. Architecture, Static Hosting (`bikespotnyc-cloud`) & File Boundaries

### 4.1 Dart Module (`lib/features/deep_linking/`)
- `deep_link_config.dart`: Defines `primaryHost` (`'bikespot.visokolov.com'`), `supportedHosts` (`{'bikespot.visokolov.com', 'bikespot-nyc.web.app'}`), `oneLinkHostSuffix` (`'.onelink.me'`), `appStoreUrl`, `playStoreUrl`, and NYC bounding box constants.
- `deep_link_target.dart`: Sealed class hierarchy (`SpotDeepLink`, `MapCameraDeepLink`, `DestinationDeepLink`, `SavedSpotsDeepLink`, `HomeDeepLink`) carrying canonical `dedupeKey` plus analytics metadata (`scheme`, `routeType`, `source`, `launchType`).
- `deep_link_parser.dart`: Pure, 100%-unit-testable parser supporting `https://<supportedHost>/...`, `bikespotnyc://...`, `geo:...`, and `ACTION_SEND` text payloads — reusing `SharedDestinationParser` for destination/map-share parsing with zero duplicated regexes.
- `native_deep_link_bridge.dart`: Unified `MethodChannel('com.visokolov.bikespotnyc/deep_links')` handling `consumeInitialLink` and `onLinkReceived` with structured payload `{raw, kind, isColdStart}`. Cleanly replaces/supersedes `IncomingDestinationBridge` so only one native channel owns incoming intents/URLs.
- `deep_link_router.dart`: Broadcast stream + pending queue with `2s` deduplication and `dispatchExternalTarget(DeepLinkTarget)` for future `P2.9` AppsFlyer integration.
- `spot_share_link_builder.dart`: Builds human-friendly share text and canonical `https://<primaryHost>/spot/<site_id>` URL for `SpotDetailsSheet` and `ParkingSpotDetails`.

### 4.2 Repository Lookup (`lib/core/data/spots_repository.dart`)
- Add `Future<ParkingSpot?> findSpotBySiteId(String siteId)` scanning cached or seeded `bike_spots.geojson` off the main isolate via `Isolate.run` (case-insensitive trimmed `site_id` match, zero network calls).

### 4.3 Native Platform Configuration
- **iOS:**
  - `ios/Runner/SceneDelegate.swift`: Subclasses `FlutterSceneDelegate`; overrides `scene(_:willConnectTo:options:)`, `scene(_:openURLContexts:)`, and `scene(_:continue:)` with host-based dispatch to the shared `AppDelegate` bridge queue.
  - `ios/Runner/AppDelegate.swift`: Hosts the shared pending-link queue and `MethodChannel('com.visokolov.bikespotnyc/deep_links')` (registered on `engineBridge.applicationRegistrar.messenger()`), plus pre-scene fallback hooks.
  - `ios/Runner/Info.plist`: Sets `UISceneDelegateClassName` to `$(PRODUCT_MODULE_NAME).SceneDelegate` and `<key>FlutterDeepLinkingEnabled</key><false/>`.
  - `ios/Runner/Runner.entitlements`: Declares `com.apple.developer.associated-domains` -> `applinks:bikespot.visokolov.com`.
  - `ios/Runner.xcodeproj/project.pbxproj`: Sets `CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;` for Debug, Profile, and Release `Runner` configurations (Team ID `KX5V8R5D9N`, Bundle ID `com.visokolov.bikespotnyc`).
- **Android:**
  - `android/app/src/main/AndroidManifest.xml`: Adds `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />` and `<intent-filter android:autoVerify="true">` for `https://bikespot.visokolov.com` with path prefixes `/spot`, `/map`, `/destination`, `/search`, `/saved` (retaining existing `ACTION_SEND`, `geo:`, and `bikespotnyc://` filters and `launchMode="singleTop"`).
  - `android/app/src/main/kotlin/com/visokolov/bikespotnyc/MainActivity.kt`: Upgrades channel to `com.visokolov.bikespotnyc/deep_links`, keeps `setIntent(intent)` in `onNewIntent`, and emits structured `{raw, kind, isColdStart}` payloads while skipping `*.onelink.me` hosts.

### 4.4 Companion Backend Static Hosting (`sokoloff06/bikespotnyc-cloud`)
Add a `"hosting"` section to `bikespotnyc-cloud/firebase.json` *(deployed live to Firebase Hosting `bikespot-nyc` serving `bikespot.visokolov.com` and `bikespot-nyc.web.app`)*:

```json
"hosting": {
  "public": "hosting/public",
  "ignore": [
    "firebase.json",
    "**/node_modules/**",
    "**/.DS_Store"
  ],
  "headers": [
    {
      "source": "/.well-known/apple-app-site-association",
      "headers": [
        { "key": "Content-Type", "value": "application/json" },
        { "key": "Cache-Control", "value": "public, max-age=3600" }
      ]
    },
    {
      "source": "/.well-known/assetlinks.json",
      "headers": [
        { "key": "Content-Type", "value": "application/json" },
        { "key": "Cache-Control", "value": "public, max-age=3600" }
      ]
    }
  ],
  "rewrites": [
    { "source": "/spot/**", "destination": "/index.html" },
    { "source": "/map", "destination": "/index.html" },
    { "source": "/map/**", "destination": "/index.html" },
    { "source": "/destination", "destination": "/index.html" },
    { "source": "/search", "destination": "/index.html" },
    { "source": "/saved", "destination": "/index.html" }
  ]
}
```

*(CRITICAL: Do **not** add `"**/.*"` to `"ignore"` — Firebase Hosting would silently skip the `.well-known/` directory. Explicit path rewrites also guarantee `/.well-known/*` is never rewritten and always returns static HTTP `200` `application/json`.)*

**`hosting/public/.well-known/apple-app-site-association`:**
```json
{
  "applinks": {
    "details": [
      {
        "appIDs": ["KX5V8R5D9N.com.visokolov.bikespotnyc"],
        "components": [
          { "/": "/spot/*" },
          { "/": "/map" },
          { "/": "/map/*" },
          { "/": "/destination" },
          { "/": "/search" },
          { "/": "/saved" }
        ]
      }
    ]
  }
}
```

**`hosting/public/.well-known/assetlinks.json`:**
```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.visokolov.bikespotnyc",
      "sha256_cert_fingerprints": [
        "F7:04:25:07:44:26:DE:31:C1:11:0D:CC:DF:0C:AD:CE:C3:2F:57:0D:1E:BD:0E:99:10:BB:4F:FA:48:2A:F0:44"
      ]
    }
  }
]
```
*(Live fingerprint sourced from Firebase Android app `1:557379891934:android:5e22b8aa0a77fc9f39884f`. Confirm in Google Play Console -> Setup -> App integrity -> App signing whether Play App Signing uses this exact certificate or a separate one to append. Never commit keystores or secret credential files.)*

> **Cloudflare Zero Trust Access Warning:** `bikespot.visokolov.com` is configured on Cloudflare as **DNS-only (`proxied: false`)** pointing to `bikespot-nyc.web.app`. Never enable Cloudflare proxying or place `/.well-known/*` behind Cloudflare Zero Trust Access — both Apple's CDN and Google's Digital Asset Links verifier require unauthenticated HTTP `200` responses with zero `302` redirects.

### 4.5 Exact File Boundaries
- **Create (`sokoloff06/bikespotnyc`):**
  - `lib/features/deep_linking/deep_link_config.dart`
  - `lib/features/deep_linking/deep_link_target.dart`
  - `lib/features/deep_linking/deep_link_parser.dart`
  - `lib/features/deep_linking/native_deep_link_bridge.dart`
  - `lib/features/deep_linking/deep_link_router.dart`
  - `lib/features/deep_linking/spot_share_link_builder.dart`
  - `ios/Runner/SceneDelegate.swift`
  - `ios/Runner/Runner.entitlements`
  - `test/features/deep_linking/deep_link_parser_and_router_test.dart`
  - `test/features/deep_linking/spot_share_and_cold_start_test.dart`
- **Modify (`sokoloff06/bikespotnyc`):**
  - `lib/core/data/spots_repository.dart` (`findSpotBySiteId`)
  - `lib/core/analytics/analytics_service.dart` (`logDeepLinkOpened`, `logSpotShared`)
  - `lib/features/map/parking_map_screen.dart` (replace `IncomingDestinationBridge` with `DeepLinkRouter` + `NativeDeepLinkBridge`, cold-start pending target queue, `spot`/`map`/`saved` handlers)
  - `lib/features/spot_details/widgets/spot_details_sheet.dart` (expanded **Share Spot** button + updated pull-up handle caption)
  - `lib/features/spot_details/parking_spot_details.dart` (**Share Spot** button)
  - `ios/Runner/AppDelegate.swift`, `ios/Runner/Info.plist`, `ios/Runner.xcodeproj/project.pbxproj`
  - `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/kotlin/com/visokolov/bikespotnyc/MainActivity.kt`
- **Supersede / Remove (during implementation PR):**
  - `lib/features/search/incoming_destination_bridge.dart` (superseded by `lib/features/deep_linking/native_deep_link_bridge.dart`)
- **Create / Modify (`sokoloff06/bikespotnyc-cloud`, separate worktree):**
  - Modify `firebase.json` (add `"hosting"` block)
  - Create `hosting/public/.well-known/apple-app-site-association`
  - Create `hosting/public/.well-known/assetlinks.json`
  - Create `hosting/public/index.html` (lightweight fallback landing page with App Store, Google Play & `bikespotnyc://` open buttons)
- **Do Not Touch (Conflict Guard):**
  - Keep `lib/features/search/shared_destination_parser.dart` intact (reuse it from `deep_link_parser.dart`).
  - Never import `appsflyer_sdk` inside `lib/features/deep_linking/` or `lib/features/map/parking_map_screen.dart`.

### 4.6 Pre-Dev Verification & Store Setup Status
- [x] **Custom domain & DNS:** `bikespot.visokolov.com` registered on Firebase Hosting (`bikespot-nyc`) with Cloudflare **DNS-only (`proxied: false`)** `CNAME` (`bikespot-nyc.web.app`) and `_acme-challenge` `TXT` records (zero Cloudflare Zero Trust Access).
- [x] **Static verification & fallback hosting deployed (`sokoloff06/bikespotnyc-cloud`):** `/.well-known/apple-app-site-association`, `/.well-known/assetlinks.json` (with Firebase Android app SHA-256), and fallback `index.html` deployed live (`HTTP/2 200`, `Content-Type: application/json`).
- [ ] **Google Play App Signing confirmation (manual):** Confirm in Google Play Console (`Setup -> App integrity -> App signing`) that `F7:04:25:07:44:26:DE:31:C1:11:0D:CC:DF:0C:AD:CE:C3:2F:57:0D:1E:BD:0E:99:10:BB:4F:FA:48:2A:F0:44` matches the **App signing key certificate** (if Play App Signing uses a separate cert, append it to `hosting/public/.well-known/assetlinks.json` and redeploy Hosting).
- [ ] **Apple Developer Associated Domains capability:** Auto-enabled by `.github/workflows/ios_build.yml` (`xcodebuild -exportArchive -allowProvisioningUpdates`) when `ios/Runner/Runner.entitlements` lands, or toggle manually beforehand in Apple Developer Portal (`Identifiers -> com.visokolov.bikespotnyc -> Associated Domains`, Team `KX5V8R5D9N`).

---

## 5. Analytics & Conversion Events

All events emit exclusively through `AnalyticsService` (`lib/core/analytics/analytics_service.dart`), never inside `Widget.build()`, using `String` or `int` parameter values:

| Event Name | Trigger Moment | Parameters (`String` / `int`) | Mark as GA4 Key Event? |
| :--- | :--- | :--- | :--- |
| `deep_link_opened` | Once per handled deep link after `2s` deduplication | `scheme` (`https` \| `bikespotnyc` \| `geo` \| `share_text` \| `onelink`), `route_type` (`spot` \| `map` \| `destination` \| `search` \| `saved` \| `home`), `source` (`native` \| `appsflyer`), `launch_type` (`cold` \| `warm`), `resolved` (`true` \| `false`), optional `site_id` | No |
| `spot_shared` | Once when user taps **Share Spot** in `SpotDetailsSheet` or `ParkingSpotDetails` | `borough`, `site_id`, `rack_type`, `link_type` (`native_https` \| `onelink`) | No |

**Existing Event Continuity:**
- `parking_details` continues firing once when a `spot` deep link opens `SpotDetailsSheet`.
- `navigation` (GA4 Key Event `13260137438`) continues firing once when a user taps **Navigate**.
- `destination_searched` continues firing with `source: 'share_intent'` for `destination`, `geo:`, and `ACTION_SEND` routes.

---

## 6. Verification Plan

- [ ] `dart analyze` passes with zero errors or warnings.
- [ ] `flutter test` passes, covering:
  - `DeepLinkParser` across `https://<host>/...`, `bikespotnyc://...`, `geo:...`, `ACTION_SEND`, malformed/out-of-NYC coordinates, and `*.onelink.me` rejection on native parser.
  - `DeepLinkRouter` `2s` deduplication window and external `dispatchExternalTarget()` injection (simulating `P2.9` AppsFlyer adapter).
  - `SpotsRepository.findSpotBySiteId` against real `assets/spots.geojson` (case-insensitive hit, unknown miss, zero network calls).
  - `SpotShareLinkBuilder` canonical URL and copy format.
  - `SpotDetailsSheet` expanded **Share Spot** button & `ParkingSpotDetails` WCAG checks (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`) in light & dark mode plus zero overflow at `320x480` & `480x320` (`2.0x` text scale).
  - `ParkingMapScreen` cold-start queue holding a deep-linked target until map style/layers finish installing.
- [ ] Verified in `flutter_a11y_agent` review.
- [ ] **iOS Simulator Verification (ad-hoc signed build):**
  - `xcrun simctl openurl booted "bikespotnyc://spot/S.0032922"`
  - `xcrun simctl openurl booted "https://bikespot.visokolov.com/spot/S.0032922"`
  - `curl -i https://bikespot.visokolov.com/.well-known/apple-app-site-association` (confirm HTTP `200`, `Content-Type: application/json`, zero redirects).
- [ ] **Android Emulator / Device Verification:**
  - `adb shell am start -W -a android.intent.action.VIEW -d "bikespotnyc://spot/S.0032922" com.visokolov.bikespotnyc`
  - `adb shell am start -W -a android.intent.action.VIEW -d "https://bikespot.visokolov.com/spot/S.0032922" com.visokolov.bikespotnyc`
  - `adb shell pm get-app-links com.visokolov.bikespotnyc` (confirm `verified` for `bikespot.visokolov.com`).
  - `curl -i https://bikespot.visokolov.com/.well-known/assetlinks.json` (confirm HTTP `200`, `Content-Type: application/json`, matching Play App Signing SHA-256).
- [ ] **AppsFlyer Coexistence Sanity Check:** Confirm `FlutterDeepLinkingEnabled = false` (`Info.plist`) and `flutter_deeplinking_enabled = false` (`AndroidManifest.xml`) prevent Safari bounce loops, and confirm `*.onelink.me` hosts are ignored by native `DeepLinkBridge` dispatch.
