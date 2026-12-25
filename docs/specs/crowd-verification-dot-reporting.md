# Feature Spec: Crowd Verification, Rack Photos & NYC DOT / 311 Integration

- **Slug:** `crowd-verification-dot-reporting`
- **Roadmap ID:** `DEV-P2-7` (`P2.8`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Implemented on develop (backend pending live provisioning approval)`
- **Target Module(s):** `sokoloff06/bikespotnyc-cloud` (`firestore.rules`, `firestore.indexes.json`, `storage.rules`, `firebase.json`, `functions/nyc_311_etl.py`, `functions/crowd_aggregation.py`, `functions/main.py`) + `sokoloff06/bikespotnyc` (`lib/features/crowd_reports/`, `lib/core/analytics/analytics_service.dart`, `lib/features/spot_details/widgets/spot_details_sheet.dart`, `lib/features/map/parking_map_screen.dart`, `lib/main.dart`)

---

## 1. Problem & Evidence
- **User Problem:** NYC Open Data (`592z-n7dk`) lags behind sidewalk construction, removed racks, damaged/bent staples, and blocked corrals. Cyclists arriving at a listed rack that is missing or broken waste time and lose trust in the app. Conversely, riders who discover a broken/missing rack have no quick way to alert either fellow cyclists or NYC DOT.
- **Verified NYC 311 / DOT Constraints (2026-12-25):**
  - **No public write API exists** for creating NYC 311 tickets (NYC retired its public Open311 write endpoints; portal submissions run through Microsoft Dynamics CRM).
  - **Official NYC 311 Bike Rack Complaint page:** `https://portal.311.nyc.gov/article/?kanumber=KA-01072` (covers damaged/bent/loose, missing, graffiti, and usable abandoned bikes).
  - **Official NYC 311 Bike Rack Request page:** `https://portal.311.nyc.gov/article/?kanumber=KA-02576` (requesting new public racks).
  - **Official SMS / Phone channels:** SMS `311-692` (`sms:311692?body=...` using `%20` encoding) and phone `311`.
  - **Live Read Dataset (`erm2-nwe9`):** NYC Open Data *311 Service Requests from 2020 to Present* actively publishes DOT tickets with `agency = 'DOT'` and `complaint_type = 'Bike Rack'` (e.g., descriptor `'Damaged/Bent/Loose/Leaning'`, `'Abandoned Bike'`, status `'In Progress'`, `'Open'`, `'Pending'`, `'Assigned'`).

---

## 2. Backend Data Model, Rules & Moderation (App Store Guideline 1.2)
- **Firestore (`bikespot-nyc`, `(default)` database, `us-central1`):**
  - `spot_reports/{siteId}/votes/{uid}` (auth owner read/create/update/delete; `hasOnly` allowlist `['siteId', 'uid', 'status', 'createdAt', 'updatedAt', 'photoPath', 'photoHidden', 'dotReported']`; `createdAt`/`updatedAt == request.time`; `createdAt` and `photoHidden` immutable on update so flagged authors cannot unhide moderated photos).
  - `spot_summaries/{siteId}` (public single-document `get`, `list: false` to prevent scraping, writes restricted to Admin SDK via Cloud Functions trigger `on_spot_vote_written`).
  - `photo_flags/{photoKey}/flags/{uid}` (where `photoKey == siteId + '__' + photoUid`; auth create-only with `reason in ['inappropriate', 'not_a_bike_rack', 'privacy_pii', 'spam']`, own `get`, `list: false`, no update/delete).
  - Explicit deny-all fallback on `/{document=**}`.
- **Cloud Storage (`bikespot-nyc.firebasestorage.app`):**
  - `/files/nyc_311_tickets.json`: public read-only (`allow write: if false;`), populated daily at `09:45` UTC by `fetch_nyc_311_tickets_daily`.
  - `/spot_photos/{siteId}/{fileName}`: public read; authenticated create/overwrite restricted to `fileName == request.auth.uid + '.jpg'`, `<= 2 MiB`, `contentType == 'image/jpeg'`; authenticated owner delete.
  - Explicit deny-all fallback on `/{allPaths=**}` preserved.
- **Instant UGC Moderation (App Store Guideline 1.2):**
  - Trigger `on_photo_flag_created` runs immediately on any created flag doc: sets `photoHidden: true` on `spot_reports/{siteId}/votes/{photoUid}`, deletes `spot_photos/{siteId}/{photoUid}.jpg` from Cloud Storage if present, and recomputes `spot_summaries/{siteId}` so the photo clears immediately.
- **Firebase Auth & App Check:**
  - Anonymous Auth enabled lazily on first report/photo/flag submission (zero sign-in friction on cold start or map browsing).
  - App Check activated non-blockingly (`AppleProvider.appAttestWithDeviceCheckFallback` / `AndroidProvider.playIntegrity`, debug providers in debug builds) in monitoring mode first before console enforcement.

---

## 3. User Experience & Acceptance Criteria
- **Happy Path:**
  1. Selecting a rack opens the collapsed `SpotDetailsSheet`. If community votes or a nearby (`<= 35m`) open NYC 311 DOT ticket exist, a high-contrast `SpotCommunityStatusBadge` (icon + text) appears below the metadata line.
  2. Expanding the sheet (pull-up handle) reveals `SpotCommunityStatusSection` below Street View:
     - **Open NYC 311 DOT ticket banner** (when matched within `35m`): descriptor, status, created date, and resolution description.
     - **Latest community rack photo** (when `latestPhotoUrl` is present) with a **Report photo** button opening a flag-reason picker (`Inappropriate`, `Not a bike rack`, `Privacy / personal info`, `Spam`). Flagging hides the photo optimistically on-device and triggers backend removal.
     - **1-tap community check-in buttons** (`Still there`, `Damaged / Loose`, `Missing`, `Blocked`) highlighting the user's active vote and showing inline confirmation.
     - **Optional Add Rack Photo** button (Camera / Photo Library via `image_picker`, resized `<= 1600x1600`, JPEG quality `80`, validated `<= 2 MiB`).
     - **Report to NYC DOT (311)** button (plus a contextual prompt right after tapping **Missing** or **Damaged / Loose**).
  3. Tapping **Report to NYC DOT (311)** opens `NycDotReportSheet` with a preview of the formatted report (issue, `Site ID`, street address + cross-streets + borough, rack type, 5-decimal GPS coordinates) and actions: **Copy Details & Open NYC 311** (`KA-01072`), **Text NYC 311 (311-692)** (`sms:311692?body=...`), **Copy Report**, and **Call 311**.
- **Platform Behavior:**
  - **iOS (`Cupertino`):** Rounded Cupertino modal sheets, `CupertinoActionSheet` for photo source & flag reason pickers, `CupertinoButton` controls.
  - **Android (`Material`):** Material 3 `showModalBottomSheet`, Material buttons and bottom sheets.
- **Edge Cases & Offline Behavior:**
  - Zero-vote, zero-ticket spots hide the collapsed badge cleanly.
  - Offline / missing backend degrades gracefully: cached 311 tickets and in-memory 5-minute summary cache load without throwing; failed submissions show an inline status message and never crash.
  - Missing/corrupt photo URLs render an accessible fallback container.
- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - Tap targets `>= 48x48` dp on Android and `>= 44x44` pt on iOS across all check-in, photo, flag, and 311 controls.
  - Explicit `Semantics` labels/roles (`button`, `selected`, `header`, `liveRegion`, `SemanticsRole.dialog` + `scopesRoute` on modals).
  - Never rely on color alone for status consensus badges (always pair icon + label).
  - `>= 4.5:1` contrast in light/dark themes and zero overflow at `2.0x` text scale on `320x480`.

---

## 4. Architecture & File Boundaries
- **Backend (`bikespotnyc-cloud`):**
  - Create: `firestore.rules`, `firestore.indexes.json`, `functions/nyc_311_etl.py`, `functions/test_nyc_311_etl.py`, `functions/crowd_aggregation.py`, `functions/test_crowd_aggregation.py`
  - Modify: `storage.rules`, `firebase.json`, `functions/main.py`, `AGENTS.md`
- **Mobile (`bikespotnyc`):**
  - Create:
    - `lib/features/crowd_reports/models/spot_report_models.dart`
    - `lib/features/crowd_reports/nyc_311_tickets_repository.dart`
    - `lib/features/crowd_reports/nyc_dot_report_launcher.dart`
    - `lib/features/crowd_reports/crowd_report_service.dart`
    - `lib/features/crowd_reports/app_check_bootstrap.dart`
    - `lib/features/crowd_reports/widgets/nyc_dot_report_sheet.dart`
    - `lib/features/crowd_reports/widgets/spot_community_status_section.dart`
    - `test/features/crowd_reports/crowd_report_service_test.dart`
    - `test/features/crowd_reports/nyc_311_tickets_repository_test.dart`
    - `test/features/crowd_reports/nyc_dot_report_launcher_test.dart`
    - `test/features/crowd_reports/crowd_report_widgets_a11y_test.dart`
  - Modify:
    - `pubspec.yaml` / `pubspec.lock` (`cloud_firestore`, `firebase_auth`, `firebase_app_check`, `image_picker`)
    - `ios/Runner/Info.plist` (`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `sms` & `tel` in `LSApplicationQueriesSchemes`)
    - `android/app/src/main/AndroidManifest.xml` (`sms` & `tel` `<queries>` intents)
    - `lib/core/analytics/analytics_service.dart`
    - `lib/features/spot_details/widgets/spot_details_sheet.dart`
    - `lib/features/map/parking_map_screen.dart`
    - `lib/main.dart`
    - `docs/roadmap.md`, `AGENTS.md`
- **Conflict Guard:** Do not modify `ios/Runner.xcodeproj/project.pbxproj` `OTHER_LDFLAGS`, and never set `FIREBASE_ANALYTICS_WITHOUT_ADID=true`.

---

## 5. Analytics & Conversion Events
| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event / Ads Conversion? |
| :--- | :--- | :--- | :--- |
| `spot_report_submitted` | Once after a community vote succeeds | `borough`, `site_id`, `rack_type`, `status`, `has_photo` (`'true'`/`'false'`) | No |
| `dot_311_handoff_opened` | Once when a user invokes NYC 311 web/SMS/call/copy action | `borough`, `site_id`, `rack_type`, `channel` (`'web_311'`/`'sms_311'`/`'call_311'`/`'copy_only'`), `issue_status` | No |
| `spot_photo_flagged` | Once when a user flags a community rack photo | `site_id`, `reason` | No |

---

## 6. Verification Plan
- [ ] Python unit tests pass (`test_secure_parking_etl.py`, `test_nyc_311_etl.py`, `test_crowd_aggregation.py`).
- [ ] `firebase_validate_security_rules` passes with zero errors/warnings for both `firestore.rules` and `storage.rules`.
- [ ] `dart analyze` passes with zero issues in `bikespotnyc`.
- [ ] `flutter test` passes across all existing `129` tests plus new `crowd_reports` unit, widget, and WCAG guideline tests (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`).
- [ ] Verified in `flutter_a11y_agent` review.
- [ ] Live cloud provisioning (`(default)` Firestore in `us-central1`, Anonymous Auth, `firebase deploy --only auth,firestore,storage,functions`, manual scheduler trigger) performed only after explicit user approval.
