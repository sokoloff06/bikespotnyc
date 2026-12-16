# Feature Spec: iOS On-Device Measurement (ODM) Linker & Release Parity Fix

- **Slug:** `ios-odm-linker`
- **Roadmap ID:** `DEV-P0-1`
- **Owner / Strategist:** `product-strategist`
- **Status:** `Shipped in 1.2.0+14 (Verified on Xcode 26.3 + iOS 26.3.1 Universal Simulator; Merged on master, ready for Xcode archive / TestFlight upload)`
- **Target Module(s):** `ios/Runner.xcodeproj/project.pbxproj`, `ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme` *(local debug verification)*

---

## 1. Problem & Evidence
- **User & Growth Problem:**
  1. **Broken iOS Google Ads Conversion Attribution:** iOS builds bundled `GoogleAdsOnDeviceConversion` (`3.7.0`) via Swift Package Manager (`83ec4e1`, `v1.1.3+12`), but the Xcode `Runner` target omits `"$(inherited)"` and `"-lc++"` in `OTHER_LDFLAGS`, risking `[I-ACS023279] GoogleAdsOnDeviceConversion framework is not linked` and preventing Firebase Analytics from executing de-identified on-device conversion measurement.
  2. **iOS Store Build Lag:** App Store Connect (`6753570808`) remains live on `1.1.3` (`READY_FOR_SALE`, `2026-10-16`), while Google Play is already live on `1.1.4+13` (`.github/workflows/android_build.yml` automates Android only).
- **Evidence (Refreshed `2026-12-16`):**
  - **Google Ads (`9831047929`, `$1.00/day` actual cap):** `Bikes - iOS ACi` (`23244581198`, `$100/d` algorithmic priority weight) has spent **`$166.42`** all-time (`17,878` impr, `317` clicks, `6.0` conv = `$27.74` CPA), recording **`0.0` conversions across `$76.35` spend from Jun–Dec 2026** and **`0` sessions / `0` users attributed in GA4** (`2025-10-02`–`2026-12-14`), compared to `159` GA4 sessions / `81` users on `Bikes - Android ACi` (`23082239735`).
  - **Forensic Audit (`ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved` & `ios/Runner.xcodeproj/project.pbxproj`):**
    - SPM already resolves `firebase-ios-sdk` (`13.0.0`) -> `GoogleAppMeasurement` (`13.0.1`) -> `google-ads-on-device-conversion-ios-sdk` (`3.7.0`), and Firebase iOS (`1:557379891934:ios:19c9ade07b92233639884f`) has `appStoreId: 6753570808` and `teamId: KX5V8R5D9N`. No user sign-in exists, so de-identified event-based ODM applies (no PII call needed).
    - However, `ios/Runner.xcodeproj/project.pbxproj` sets `OTHER_LDFLAGS = "-ObjC";` on `Runner` target `Profile` (`L416`), `Debug` (`L600`), and `Release` (`L627`), missing `"$(inherited)"` (needed to inherit SwiftPM/xcconfig linker flags from `FlutterGeneratedPluginSwiftPackage`) and `"-lc++"` (required by `GoogleAdsOnDeviceConversion` C++ dependencies).

---

## 2. User Experience & Acceptance Criteria
- **Happy Path:**
  - Zero user-facing UI changes in `DEV-P0-1`. On iOS app install/open following a Google Ads iOS ACi tap, `GoogleAppMeasurement` successfully resolves linked `GoogleAdsOnDeviceConversion` (`3.7.0`) symbols and performs de-identified on-device conversion matching for `first_open` (`7375421225`) and `navigation` (`7446051533`).
- **Platform Behavior:**
  - **iOS (`Cupertino`):** Native Xcode linker configuration updated across `Debug`, `Release`, and `Profile` for the `Runner` target (`com.visokolov.bikespotnyc`). Firebase (`GoogleAppMeasurement`) remains the **sole iOS `SKAdNetwork` owner** until `P2.9` migrates SKAdNetwork atomically to AppsFlyer (`MKT-P0-4` GA4 SKAN schema verification dropped per `2026-12-16` user decision).
  - **`AdSupport.framework` & `FIREBASE_ANALYTICS_WITHOUT_ADID` Guardrail:** Keep `AdSupport.framework` **unlinked** in `1.2.0` (`[I-ACS044002] The AdSupport Framework is not currently linked` is expected and harmless to de-identified `GoogleAdsOnDeviceConversion`; linking `AdSupport` without an `ATTrackingManager` prompt risks App Store Guideline `5.1.2` rejection). **Never** set `FIREBASE_ANALYTICS_WITHOUT_ADID=true` (that build flag switches `FirebaseAnalytics` to `GoogleAppMeasurementCoreTarget` and strips `GoogleAdsOnDeviceConversion`).
  - **Android (`Material`):** Unaffected by this change.
- **Edge Cases & Offline Behavior:**
  - ODM and Firebase Analytics continue queuing/attributing events normally offline with zero blocking on `runApp()` or `ParkingMapScreen`.
  - `RunnerTests` (`331C8088` / `331C8089` / `331C808A`) target configurations do not need `OTHER_LDFLAGS` modified unless test host linking fails.
- **Release Handoff Note:**
  - This PR fixes the Xcode linker configuration only while keeping `pubspec.yaml` at `version: 1.1.4+13` and `lib/blueprint.md` untouched during Wave 1. After Wave 1 merges, the dedicated release agent will bump `pubspec.yaml` to `1.2.0` (`+N`), archive manually in Xcode (`Release`), upload to App Store Connect (`6753570808`) / TestFlight, and clean up `lib/blueprint.md`.
- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - No UI widgets or visual flows are modified; existing tap targets (`>=44x44` pt iOS / `>=48x48` dp Android), `Semantics`, and dynamic text scaling remain preserved and verified by the test suite.

---

## 3. Architecture & File Boundaries
- **Create:**
  - None
- **Modify:**
  - `ios/Runner.xcodeproj/project.pbxproj` — update `OTHER_LDFLAGS` in `Runner` build configurations (`249021D4217E4FDB00AE95B9 /* Profile */` L416, `97C147061CF9000F007C117D /* Debug */` L600, `97C147071CF9000F007C117D /* Release */` L627) from:
    ```text
    OTHER_LDFLAGS = "-ObjC";
    ```
    to:
    ```text
    OTHER_LDFLAGS = (
    	"$(inherited)",
    	"-ObjC",
    	"-lc++",
    );
    ```
- **Do Not Touch (Conflict Guard):**
  - `pubspec.yaml` (must stay `1.1.4+13` during Wave 1; release agent bumps `1.2.0+N`), `lib/**`, `test/**`, `android/**`, `ios/Runner/Info.plist`, `ios/Runner/AppDelegate.swift` (reserved for `P2.9`), and secret files (`ios/Runner/GoogleService-Info.plist`, `api_keys.json`).

---

## 4. Analytics & Conversion Events
No Dart `logEvent` calls are added or modified. This fix repairs iOS native ODM linkage and preserves Firebase as sole iOS `SKAdNetwork` owner for existing events:

| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event / Ads Conversion? |
| :--- | :--- | :--- | :--- |
| `first_open` (automatic) | First iOS app launch after install | Automatic SDK parameters | Yes — sole iOS Primary `DOWNLOAD` in Google Ads (`7375421225`) |
| `navigation` | User taps Navigate in `_showMapSelection` | `borough`, `site_id` | Yes — GA4 Key Event (`13260137438`) & Secondary `ENGAGEMENT` in Google Ads (`7446051533` post-`P0.2`) |

---

## 5. Verification Plan
- [x] `plutil -lint ios/Runner.xcodeproj/project.pbxproj` exits `0` with valid syntax.
- [x] `flutter build ios --simulator --debug --no-codesign --dart-define-from-file=api_keys.json` succeeds with zero linker warnings/errors (`Xcode 26.3` build `17C529` / `iOS 26.3.1`, `59.6s`).
- [x] Symbol check confirms ODM and Firebase Analytics symbols are linked into `Runner.debug.dylib`:
  ```sh
  nm -gU build/ios/iphonesimulator/Runner.app/Runner.debug.dylib | grep -iE "ODCConversion|FIRAnalytics"
  # Verified: _OBJC_CLASS_$_ODCConversionManager, _OBJC_CLASS_$_ODCConversionService, _OBJC_CLASS_$_FIRAnalytics, _OBJC_CLASS_$_FIRAnalyticsConfiguration, _OBJC_CLASS_$_FIRAnalyticsConnector
  ```
- [x] Dynamic library check confirms C++ standard library linkage:
  ```sh
  otool -L build/ios/iphonesimulator/Runner.app/Runner.debug.dylib | grep "libc++"
  # Verified: /usr/lib/libc++.1.dylib (compatibility version 1.0.0, current version 2000.67.0)
  ```
- [x] End-to-end clean ad-hoc signed Simulator launch on `iPhone 17` (`iOS 26.3`, `xcrun simctl uninstall` clean container) with **no `--no-codesign`** (avoiding `-34018` Keychain entitlement errors), launched with `-FIRDebugEnabled` and streamed via `xcrun simctl spawn <UDID> log stream --level debug`, confirms the complete ODM PSM handshake:
  - `[FirebaseAnalytics][I-ACS023009] Debug logging enabled`
  - `[FirebaseAnalytics][I-ACS023278] Conversion service GoogleAdsOnDeviceConversion framework is linked: 3.8.0` and `[I-ACS023277] Conversion service enabled` (zero `[I-ACS023279]` unlinked-framework errors)
  - `<OnDeviceConversion>[I-ODC005005] Fetching config` (`muf.app-ads-services.com/muf/psm/config`, `muf/psm/groupids`, `odm.app-ads-services.com/odm/psm` HTTP `200`) -> `<OnDeviceConversion>[I-ODC007002] Validating matches` (`odm.app-ads-services.com/odm/validate` HTTP `200`)
  - `[FirebaseAnalytics][I-ACS023087] User property set. Name, value: _psmvalue_gads, ARboJLG3...vVLQ (len=318)`
  - `[FirebaseAnalytics][I-ACS023051] Logging event: origin, name, params: auto, _fx, { _fxs = psm_gads; ... }` -> `[I-ACS023044]` HTTP `204` upload to `https://app-analytics-services.com/a` (`[I-ACS044002]` AdSupport unlinked expected with zero IDFA prompt).
- [x] `flutter analyze` and `flutter test` (`25/25`) passed on `develop`.
- [ ] Post-Wave-1 release handoff: Release agent bumps `pubspec.yaml` to `1.2.0` (`+N`), archives (`Release`) & uploads via Xcode `26.3` to App Store Connect (`6753570808`), keeping Firebase `First open` ODM active (SKAN planned for atomic migration to AppsFlyer in `P2.9`; `MKT-P0-4` dropped per `2026-12-16` user decision).
