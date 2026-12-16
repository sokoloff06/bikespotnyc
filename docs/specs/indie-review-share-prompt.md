# Feature Spec: A/B-Tested Indie-Developer Review & Share Prompt

- **Slug:** `indie-review-share-prompt`
- **Roadmap IDs:** `DEV-P1-1` + `MKT-P1-1`
- **Owner / Strategist:** `product-strategist`
- **Status:** `Ready for Dev` *(Wave 2 — sequenced after `DEV-P0-2` lands `lib/core/analytics/analytics_service.dart` and `lib/features/map/`)*
- **Target Module(s):** `lib/features/review_prompt/`, `lib/core/analytics/analytics_service.dart`, `lib/features/map/parking_map_screen.dart`, `lib/features/spot_details/parking_spot_details.dart`, `lib/main.dart`, `pubspec.yaml`

---

## 1. Problem & Evidence
- **User & Growth Problem:** Cyclists actively find and navigate to NYC racks, yet BikeSpotNYC has zero social proof on either app store and no built-in referral CTA to share the app with fellow riders. Because paid UA is strictly capped at `$1.00/day` on Google Ads (`[DaD]sokolovv`), missing ratings and word-of-mouth sharing cap organic ASO ranking and reduce store listing conversion (`CVR`).
- **Evidence (Refreshed `2026-12-16`):**
  - **App Store Connect (`6753570808`) & Google Play Console (`com.visokolov.bikespotnyc`):** **`0` written reviews** on both platforms despite `311` all-time iOS users (`201` activated details, `59` navigated, `131` `navigation` events) and `282` all-time Android users (`15` navigated, `33` `navigation` events).
  - **Paid Acquisition Efficiency:** Google Play Store listing CVR is **`27.4%`** (`65/237`, Apr–Dec 2026), and Android `30d` engaged session rate is **`37.8%`** (`53.0%` all-time `app_remove`), meaning any prompt shown before repeat demonstrated utility or interrupting turn-by-turn navigation risks hurting retention.
  - **Channel Policy:** With Google Ads capped at `$1.00/day` (`~2–4` paid installs/30d), store ratings and `"Share with a Cyclist"` referrals are the highest-leverage multiplier without adding ad spend.

---

## 2. User Experience & Acceptance Criteria
- **Dependencies:** Add `in_app_review`, `firebase_remote_config`, and `share_plus` to `pubspec.yaml` in the Wave 2 implementation branch (keep Wave 1 `pubspec.yaml` at `1.1.4+13`).
- **Remote Config Experiment (`MKT-P1-1`):**
  - Parameter key: `review_prompt_variant` (in-app default: `"off"`).
  - Experiment split configured in Firebase Remote Config: **`50%` `"off"` (control)** vs. **`50%` `"after_2_navs"` (treatment)**.
  - Fetch & activate asynchronously during app startup (`fetchAndActivate()` with safe timeout / non-blocking catch) so cold start is never delayed.
- **Trigger, Frequency Caps & Happy Path:**
  1. **Track Navigation Milestone:** Each time the user taps Navigate (`_showMapSelection` -> `logNavigationStarted`), increment `SharedPreferences` integer `review_prompt_nav_count` **without delaying external Maps launch**.
  2. **Lifecycle Trigger (`AppLifecycleState.resumed`):** When the app returns to foreground (`WidgetsBindingObserver.didChangeAppLifecycleState(AppLifecycleState.resumed)` — e.g., when returning from Apple/Google Maps or on next app open), evaluate eligibility:
     - `review_prompt_variant == 'after_2_navs'`
     - `review_prompt_nav_count >= 2`
     - Not currently displaying a prompt (`_isPromptShowing == false`)
     - Cooldown satisfied: `review_prompt_last_shown_at == null` or `>= 90` days elapsed
     - Annual cap satisfied: `< 2` prompts shown within the trailing `365` days (stored timestamps/counter)
  3. **Non-Gated Indie Developer Copy (Store-Policy Compliant):**
     - Never ask a pre-filter sentiment question ("Are you enjoying the app?") or suppress negative feedback — directly comply with Apple App Store Review Guidelines (`1.1.7` / `3.2.2`) and Google Play In-App Review policies.
     - **Body Copy:** *"Hi! I'm an individual developer maintaining BikeSpot NYC for free. If it's been useful on your rides, leaving a quick rating or sharing it with a fellow NYC cyclist really helps spread the word!"*
  4. **User Actions:**
     - **Rate BikeSpot:** Logs `review_prompt_action(action: 'rate')`, records shown timestamp/annual cap, dismisses prompt, and invokes `InAppReview.instance.requestReview()` (if `await InAppReview.instance.isAvailable()`, else falls back cleanly to `openStoreListing(appStoreId: '6753570808')` or closes silently without error).
     - **Share with a Cyclist:** Logs `review_prompt_action(action: 'share')`, records shown timestamp/annual cap, dismisses prompt, and invokes `SharePlus.instance.share(...)` with NYC bike rack copy + App Store/Play Store link *(seamlessly upgradeable to a `P2.9` OneLink URL later)*.
     - **Not Now:** Logs `review_prompt_action(action: 'dismiss')`, sets `90`-day cooldown + updates annual show count (`max 2/yr`), closes prompt.
- **Platform Behavior:**
  - **iOS (`Cupertino`):** Present via `showCupertinoDialog` (`CupertinoAlertDialog`) or `CupertinoPopupSurface` modal sheet with stacked `CupertinoDialogAction` / `CupertinoButton` controls (`Rate BikeSpot` emphasized, `Share with a Cyclist`, `Not Now`).
  - **Android (`Material`):** Present via Material 3 `showDialog` (`AlertDialog`) or `showModalBottomSheet` (`useSafeArea: true`, `isScrollControlled: true`) with `FilledButton` (`Rate BikeSpot`), `OutlinedButton` (`Share with a Cyclist`), and `TextButton` (`Not Now`).
- **Edge Cases & Offline Behavior:**
  - **Offline / Remote Config Fetch Failure:** Uses cached activated value or compiled default `"off"` silently; never crashes or blocks map interaction.
  - **OS Review Quota / Simulator:** If `InAppReview.isAvailable()` returns `false` or throws `PlatformException`, fail gracefully without showing error alerts; cooldown still prevents nagging.
  - **Rapid `AppLifecycleState.resumed` Transitions:** Guard with in-memory `_isPromptShowing` lock and persist `last_shown_at` immediately upon presentation so notification-shade/app-switcher toggles cannot trigger duplicate prompts.
  - **Share Cancelled:** Dismissing the native share sheet triggers zero errors.
  - **Mounted Check:** Confirm `mounted` / `context.mounted` after `await` before presenting dialog or launching review/share sheets.
- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - All 3 interactive actions (**Rate BikeSpot**, **Share with a Cyclist**, **Not Now**) satisfy `>=48x48` dp (Android) / `>=44x44` pt (iOS) minimum tap target sizes.
  - Explicit `Semantics` (`header: true` on title, `button: true` with descriptive labels on all actions, `liveRegion` / focus announcement on dialog open).
  - Scrollable message container (`SingleChildScrollView`) so `200%+` dynamic text scaling causes zero overflow, with `>=4.5:1` contrast in light & dark system themes.

---

## 3. Architecture & File Boundaries
Requires `DEV-P0-2` merged on `develop` first (`lib/core/analytics/analytics_service.dart` and `lib/features/map/`).

- **Create:**
  - `lib/features/review_prompt/review_prompt_service.dart` (Remote Config reader, `SharedPreferences` nav count / `90`-day cooldown / `2`/yr cap logic, `recordNavigation()`, `shouldShowPrompt()`, `markShown()`)
  - `lib/features/review_prompt/review_prompt_dialog.dart` (platform-adaptive `Cupertino` / `Material` prompt UI + `InAppReview` + `SharePlus` invocation)
  - `test/features/review_prompt/review_prompt_service_test.dart`
  - `test/features/review_prompt/review_prompt_dialog_test.dart`
- **Modify:**
  - `pubspec.yaml` (Wave 2 implementation branch: add `in_app_review`, `firebase_remote_config`, `share_plus`)
  - `lib/core/analytics/analytics_service.dart` (add `logReviewPromptShown` and `logReviewPromptAction`)
  - `lib/main.dart` (provide `ReviewPromptService` and fire non-blocking Remote Config `fetchAndActivate()`)
  - `lib/features/map/parking_map_screen.dart` (minimal `WidgetsBindingObserver` `didChangeAppLifecycleState` hook calling `ReviewPromptController` on `AppLifecycleState.resumed`)
  - `lib/features/spot_details/parking_spot_details.dart` (call `ReviewPromptService.recordNavigation()` inside `_showMapSelection`)
- **Do Not Touch (Conflict Guard):**
  - Do not modify `lib/core/data/spots_repository.dart`, `lib/core/models/parking_spot.dart`, `lib/features/spot_details/widgets/adaptive_details_body.dart` (reserved for `DEV-P2-1`), or `ios/Runner.xcodeproj/project.pbxproj`.

---

## 4. Analytics, Experiment & Conversion Events
Events emit strictly through `AnalyticsService` on presentation/tap callbacks — never inside `Widget.build()`.

| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event / Ads Conversion? |
| :--- | :--- | :--- | :--- |
| `review_prompt_shown` | Once when prompt dialog displays on `AppLifecycleState.resumed` | `variant` (`after_2_navs`), `nav_count` | No |
| `review_prompt_action` | When user taps **Rate BikeSpot**, **Share with a Cyclist**, or **Not Now** | `action` (`rate` \| `share` \| `dismiss`), `variant`, `nav_count` | No |

- **A/B Experiment Guardrails (`MKT-P1-1`):**
  - **Primary Success Metrics:** App Store & Play Store written review growth (`0 -> >0`) and organic share rate (`review_prompt_action` with `action='share'`).
  - **Mandatory Non-Degradation Guardrails:** Compare `"after_2_navs"` vs. `"off"` cohorts in GA4 Explorations on **7-day user retention** and **`navigation` events per user**. Immediately revert Remote Config `review_prompt_variant` to `100% "off"` if either guardrail degrades statistically or user uninstalls spike.

---

## 5. Verification Plan
- [ ] `flutter analyze` passes with zero errors or warnings.
- [ ] `flutter test` passes:
  - Service unit tests: `variant == "off"` suppresses prompt; `nav_count < 2` suppresses prompt; `nav_count >= 2` + `"after_2_navs"` shows once; `90`-day cooldown blocks prompt until day `90`; max `2`/yr cap blocks 3rd prompt within `365` days; concurrent `resumed` events cannot double-trigger.
  - Widget tests: iOS (`Cupertino`) & Android (`Material`) prompt rendering, non-gated indie copy, `Rate` / `Share` / `Not Now` callbacks, analytics assertions (`review_prompt_shown` & `review_prompt_action`), `2.0x` text scale overflow check, and accessibility checks (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`).
- [ ] Verified in `flutter_a11y_agent` review.
- [ ] Manual verification checklist:
  - On iOS Simulator & Android Emulator: navigate twice -> background & resume app -> verify prompt appears only on resume (`AppLifecycleState.resumed`) -> verify **Share with a Cyclist** opens native share sheet, **Rate BikeSpot** triggers `InAppReview`, **Not Now** enforces cooldown; test Remote Config `"off"` override suppresses prompt; verify GA4 DebugView receives `review_prompt_shown` and `review_prompt_action`.
