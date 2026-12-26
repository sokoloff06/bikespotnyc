# Feature Spec: iOS ATT Prompt Timing Experiment (Remote Config)

- **Slug:** `ios-att-remote-config`
- **Owner / Strategist:** `product-strategist` & `growth-analyst`
- **Status:** `Implemented on develop (Wave 3 — 100% after_location live for testing; [PENDING PROD EXPERIMENT v1.4.0])` *(merged in `b735c31` / `ba3aa8d`)*
- **Target Module(s):** `lib/core/config/remote_config_service.dart`, `lib/features/att/att_prompt_service.dart`, `lib/features/review_prompt/review_prompt_observer.dart`, `ios/Runner/AppDelegate.swift`, `ios/Runner/Info.plist`, `remoteconfig.template.json`

---

## 1. Problem & Evidence
- **Goal:** Enable iOS App Tracking Transparency (`ATTrackingManager`) and link `AdSupport.framework` cleanly (resolving Firebase Analytics `[I-ACS044002]` while keeping `GoogleAdsOnDeviceConversion` `3.8.0` active) and test **when** to prompt iOS riders for maximum opt-in rate with zero retention penalty.
- **Experiment Design (Orthogonal to `MKT-P1-1` Review Prompt):**
  - **Current Pre-Release / Testing State (`2026-12-21`, live in Firebase Remote Config):** `att_prompt_variant` is set to **`100%` `"after_location"`** in `remoteconfig.template.json` (tagged `[PENDING PROD EXPERIMENT v1.4.0]`) so local/TestFlight testing and Apple App Review deterministically trigger the ATT prompt after the Location dialog.
  - **Production Experiment Rollout (Stage 5b — activate once iOS `v1.4.0` reaches `READY_FOR_SALE`):** Add conditions using independent percentile seed `exp_ios_att_timing_v1` in `remoteconfig.template.json`:
    - `att_after_first_spot_33` (`percent('exp_ios_att_timing_v1') <= 33`, `33%`): `'after_first_spot'` — prompts ~800ms after the rider taps their first rack pin.
    - `att_after_first_nav_33` (`percent('exp_ios_att_timing_v1') between 33 and 66`, `33%`): `'after_first_nav_resume'` — prompts on the first `AppLifecycleState.resumed` after `navCount >= 1` (suppressing `ReviewPromptDialog` during that same resume cycle so two modals never stack).
    - Default (`34%`): `'after_location'` — prompts ~600ms after the Location permission flow settles.

---

## 2. User Experience, Policy & Technical Guardrails
- **No Pre-Prompt Sentiment Gating:** Calls Apple's native `ATTrackingManager.requestTrackingAuthorization` directly (no custom fake modal).
- **`NSUserTrackingUsageDescription` (`ios/Runner/Info.plist`):**
  > *"BikeSpot NYC is built by a solo indie developer and free to use. Allowing tracking helps measure which cycling ads help NYC riders discover the app."*
- **UIScene Active Guard (`ios/Runner/AppDelegate.swift`):** Retries checking `UIApplication.shared.applicationState == .active` up to `10 x 300ms` so the OS dialog is never silently dropped while transitioning back from the Location dialog.
- **ODM Guardrail (`DEV-P0-1`):** Never set `FIREBASE_ANALYTICS_WITHOUT_ADID=true`; keep `OTHER_LDFLAGS = ("$(inherited)", "-ObjC", "-lc++")`.
- **Android Behavior:** Complete no-op on Android (`defaultTargetPlatform != TargetPlatform.iOS`).
- **Mandatory App Store Release Gate (Before Promoting Binary to App Store Review):**
  - Update **App Store Connect -> App Privacy** to declare **Device ID** (IDFA/IDFV), **Advertising Data**, and **Product Interaction** as **Used for Tracking**.
  - Update the published Privacy Policy URL if needed.

---

## 3. Architecture & File Boundaries
- **Create:**
  - `lib/core/config/remote_config_service.dart`
  - `lib/features/att/att_prompt_service.dart`
  - `remoteconfig.template.json`
  - `test/core/remote_config_service_test.dart`
  - `test/features/att/att_prompt_service_test.dart`
- **Modify:**
  - `firebase.json` (`"remoteconfig"` template mapping)
  - `lib/core/analytics/analytics_service.dart` (`UserPropertySink`, `rc_review_variant`, `rc_att_variant`, `att_prompt_requested`, `att_prompt_result`)
  - `lib/features/review_prompt/review_prompt_service.dart` (`SharedRemoteConfigReviewSource`)
  - `lib/features/review_prompt/review_prompt_observer.dart` (mutual exclusion on resume)
  - `ios/Runner/Info.plist`, `ios/Runner/AppDelegate.swift`

---

## 4. Analytics & Cohort Comparison Events
| Event / User Property | Trigger Moment | Parameters / Values |
| :--- | :--- | :--- |
| `rc_review_variant` *(User Property)* | After `RemoteConfigService.initAndFetch()` | `'after_2_navs'` \| `'control'` \| `'off'` |
| `rc_att_variant` *(iOS User Property)* | After `RemoteConfigService.initAndFetch()` | `'after_location'` \| `'after_first_spot'` \| `'after_first_nav_resume'` |
| `att_prompt_requested` | Immediately before `ATTrackingManager.requestTrackingAuthorization` | `variant`, `trigger` (`location_completed` \| `first_spot_tap` \| `first_nav_resume`) |
| `att_prompt_result` | When `ATTrackingManager` returns | `variant`, `trigger`, `status` (`authorized` \| `denied` \| `restricted` \| `notDetermined`) |

---

## 5. Verification Plan
- [x] Unit tests verify all 3 arms, Android no-op, already-determined skip, once-only persistence, and resume mutual exclusion with `ReviewPromptDialog`.
- [x] Ad-hoc signed `flutter build ios --simulator --debug` links `ODCConversionManager`, `ATTrackingManager`, and `ASIdentifierManager` cleanly (`nm` / `otool -L`).
- [x] User approves `remoteconfig.template.json` before `firebase deploy --only remoteconfig`. *(Deployed live at Version `2` with `att_prompt_variant = 100% 'after_location'`.)*
- [ ] App Store Connect **App Privacy** `"Used for Tracking"` declared prior to production submission.
