# BikeSpotNYC Canonical 5-Stage Release Flow

This runbook defines the exact, repeatable release lifecycle for **BikeSpotNYC** (`com.visokolov.bikespotnyc`, Apple App ID `6753570808`). Every release follows the same 5 stages so tested internal/TestFlight binaries promote to production **in separate CI runs with zero extra commits, merges, or binary rebuilds**.

```mermaid
flowchart LR
  S1["1. Prep & bump on develop<br/>(refresh assets/spots.geojson)"] --> S2["2. test/* tag or dispatch on develop<br/>(Play Internal + TestFlight + What to Test)"]
  S2 --> S3["3. Optional full store info prep<br/>(workflow_dispatch prepare_only / internal)"]
  S3 --> S4["4. Testing<br/>(User verification gate)"]
  S4 --> S5["5. Merge develop -> master (0 rebuilds)<br/>& workflow_dispatch promote on master"]
  S5 --> S5B["5b. Activate pending<br/>Remote Config experiments"]
```

---

## Pre-Merge Release Prep (Before Stage 1)

All version bumps, release notes, and store metadata defaults **must be committed on `develop` before merging into `master`**, so Stages 3 and 5 never require additional commits or merges.

Work in an isolated worktree off `origin/develop` (never edit inside `/Users/homac/bikespotnyc`):

```sh
git -C /Users/homac/bikespotnyc fetch origin
git -C /Users/homac/bikespotnyc worktree add -b release/<X.Y.Z> /tmp/bikespotnyc-wt-release-<X.Y.Z> origin/develop
```

### 1. Choose Version & Build Number (`pubspec.yaml`: `X.Y.Z+N`)
- Check the highest existing build numbers first so `+N` never collides:
  - App Store Connect (`app-store-connect` MCP `list_builds` with `appId: "6753570808"`).
  - Current `pubspec.yaml` and Google Play Console `internal` / `production`.
- Increment `+N` by `1` above the highest uploaded build across both stores.
- **Avoid unnecessary `X.Y.Z` (major/minor/patch) bumps** between TestFlight iterations for the same unreleased version—changing `CFBundleShortVersionString` triggers a new Apple External Beta App Review, whereas bumping only `+N` does not.

### 2. Update Version & Store Metadata Files Together
Stage these files in your release branch on `develop`:
1. **`pubspec.yaml`:** `version: X.Y.Z+N` (used automatically by `android_build.yml`, `ios_build.yml`, `promote_play_production.py`, and `submit_ios_production.py`).
2. **`distribution/whatsnew/whatsnew-en-US`:** Plain-text release notes (**strictly `<= 500` characters** for Google Play).
3. **`distribution/play_release.json`:** Update `"versionCode": N` and `"releaseName": "X.Y.Z"`.
4. **`distribution/ios_release.json`:** Update `"versionString": "X.Y.Z"`, `"buildVersion": "N"`, **`"buildId": ""`** (leave empty so `submit_ios_production.py` resolves the newly uploaded `VALID` build dynamically), `"whatsNew"`, and `"reviewNotes"`.
5. **Docs (`README.md`, `blueprint.md`, `AGENTS.md`):** Sync the current version string (`X.Y.Z+N`).

> **Note:** Both `scripts/promote_play_production.py` and `scripts/submit_ios_production.py` compare `pubspec.yaml` against `distribution/*_release.json` and automatically prefer `pubspec.yaml` if its build number is higher, and also accept optional `workflow_dispatch` inputs if notes or build numbers need last-minute overrides without committing.

### 2b. UI-Change Gate — Store Descriptions & Screenshots
Whenever a release introduces new UI elements or updates existing visuals (map colors/layers, filter bars, zoom/location controls, sheets, dialogs, themes/dark mode, or user flows):
1. **Refresh Screenshots:** Run the automated capture harness inside your clean release worktree (with gitignored Firebase configs symlinked temporarily and `api_keys.json` passed by path):
   ```sh
   python3 scripts/capture_store_screenshots.py --platform all --repo-root /tmp/bikespotnyc-wt-release-<X.Y.Z> --api-keys /Users/homac/bikespotnyc/api_keys.json
   ```
   This builds the standalone driver (`scripts/screenshot_driver.dart`) without modifying `lib/**`, captures 4 deterministic scenes across iOS `APP_IPHONE_67` (`1260x2736`), iPad `APP_IPAD_PRO_3GEN_129` (`2064x2752`), and Android `phoneScreenshots` (`1080x1920`), and flattens every PNG to opaque 24-bit sRGB (`color_type == 2`, zero alpha).
2. **Visually Inspect:** Open the generated PNGs under `distribution/screenshots/en-US/` and verify crisp Mapbox tiles, clean `9:41` / demo status bars, zero loading spinners, and readable controls/cards.
3. **Update Store Copy:** Update [distribution/store_listing/en-US.json](../distribution/store_listing/en-US.json) whenever visible capabilities, highlights, or terminology change (`play.title <= 30`, `play.shortDescription <= 80`, `ios.subtitle <= 30`, `ios.promotionalText <= 170`, `ios.keywords <= 100`, shared `description <= 4000`) with zero unshipped claims or internal telemetry/SDK jargon.
4. **Validate Assets & Scripts:** Run `python3 scripts/test_store_release_scripts.py` and stage `distribution/store_listing/` + `distribution/screenshots/` on `develop` alongside the release prep commit **before** Stage 1 (`develop -> master`). Updating only `distribution/**` or `scripts/**` does **not** trigger binary rebuilds on `master`.

### 2a. Release Notes Style Guide (Friendly Indie Voice)
- **Persona & Tone:** Write as a solo indie developer and fellow NYC cyclist talking directly to riders (`"I"`, `"you"` — warm, conversational, humble, and practical, matching [ReviewPromptDialog](../lib/features/review_prompt/review_prompt_dialog.dart)). Never use corporate or generic boilerplate (*"We are pleased to announce..."*, *"Performance, reliability, and analytics improvements"*).
- **Rider Moments Over Engineering Plumbing:** Frame every point around real NYC riding situations (loading immediately with zero bars outside a subway station, easier curb-side reading in bright sun or night rides, spotting street corrals faster). **Never** expose internal telemetry, tracking, or SDK implementation details in public release notes — strictly ban any mention of **conversion tracking, ad measurement, attribution, analytics, A/B tests, Remote Config, SKAdNetwork, ODM, Crashlytics**, *"GeoJSON atomic rename"*, or *"Isolate"*.
- **Formatting & Store Limits:**
  - Use plain text only (no Markdown `**bold**` or URLs, which render literally in App Store and Google Play release notes).
  - **Google Play (`distribution/whatsnew/whatsnew-en-US`):** Strictly **`<= 500` characters** (aim for `280–450` chars: a short warm opener, 2–3 concise rider-benefit bullets, and a friendly sign-off such as `"Safe rides out there!"`).
  - **Apple App Store & TestFlight (`distribution/ios_release.json` `"whatsNew"`):** Reuse the same `<= 500`-char copy (or lightly expand up to `~650` chars if helpful, well under Apple's `4,000`-char limit). Keep `"reviewNotes"` factual and instructional for Apple App Review testers.
- **User Approval Step:** Draft the friendly indie release notes (reporting the exact character count) and share them with the user for approval before finalizing a release or updating live store notes.

**Approved Reference Example (`409` characters — fits Google Play & App Store):**
```text
Thanks for riding with BikeSpot NYC! Here's what's new:

- Loads instantly, even offline: all 36,800+ NYC bike racks and corrals now live right on your phone, so the map opens right away—even with zero bars outside the subway. New DOT racks still update quietly in the background.
- Easier to read curb-side: sharper dark-mode contrast, clearer buttons, and smoother large-text support.

Safe rides out there!
```

### 2c. Refresh Bundled `assets/spots.geojson` (Every Release)
- Always ship the freshest NYC DOT bike rack snapshot inside `assets/spots.geojson` (`592z-n7dk.geojson`, compact JSON) so new installs open immediately with up-to-date racks even offline.
- At runtime, `ParkingMapScreen` checks Firebase Storage `/files/bike_spots.geojson` and `/files/secure_parking.geojson` both on cold start and on warm resume when `>= 6h` have elapsed since the last check.

### 3. Run Mandatory Quality Checks
Inside `/tmp/bikespotnyc-wt-release-<X.Y.Z>`:
```sh
/Users/homac/dev/flutter/bin/flutter analyze
/Users/homac/dev/flutter/bin/flutter test
python3 scripts/test_store_release_scripts.py
```
Do not proceed until `flutter analyze` reports `No issues found!` and all automated tests pass (`All tests passed!`).

---

## Stage 1: Land Prep on `develop` & Trigger Test Tag

Commit explicit file paths only (`git add <file1> <file2> ...`) and merge `--no-ff` into `develop`. **Do NOT merge to `master` yet** — `master` stays strictly tested-only and no longer auto-triggers uploads:

```sh
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> commit -m "chore(release): prepare vX.Y.Z+N"
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> fetch origin
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> checkout --detach origin/develop
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> merge --no-ff release/<X.Y.Z> -m "Merge branch 'release/<X.Y.Z>' into develop"
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> push origin HEAD:develop

git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> tag test/X.Y.Z-bN
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> push origin test/X.Y.Z-bN

git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> branch -d release/<X.Y.Z>
git -C /Users/homac/bikespotnyc worktree remove /tmp/bikespotnyc-wt-release-<X.Y.Z>
git -C /Users/homac/bikespotnyc fetch origin
git -C /Users/homac/bikespotnyc merge --ff-only origin/develop
```

Pushing a **`test/*` tag** (or running `workflow_dispatch` on `develop`) triggers `android_build.yml` (Play `internal`) and `ios_build.yml` (TestFlight + automatic `"What to Test"` via `prepare_testflight` job). PRs to `master` run analyze/tests/build only (no upload). Promotion workflows (`play_promote_production.yml` and `ios_appstore_release.yml`) remain **`workflow_dispatch`-only**.

---

## Stage 2: `internal track` (Play Internal & TestFlight + Auto "What to Test")

Both CI build workflows run in parallel from the `test/X.Y.Z-bN` tag (or `workflow_dispatch` on `develop`):
- **Android ([.github/workflows/android_build.yml](../.github/workflows/android_build.yml), `ubuntu-latest`):**
  - Runs `flutter pub get`, `flutter analyze`, `flutter test`, builds a signed release `.aab`, extracts `releaseName` from `pubspec.yaml`, and uploads to Google Play's **`internal`** track (`status: completed`, `whatsNewDirectory: distribution/whatsnew`).
- **iOS ([.github/workflows/ios_build.yml](../.github/workflows/ios_build.yml), `macos-15-intel`, Xcode `26.3` + `prepare_testflight` on `ubuntu-latest`):**
  - Runs `flutter analyze`, `flutter test`, activates `flutterfire_cli`, builds `flutter build ipa --release --no-codesign`, strips unbound `arm64-apple` ad-hoc signatures from embedded `.framework`s via `codesign --remove-signature`, Cloud-Signs/uploads to **TestFlight** (`ITSAppUsesNonExemptEncryption = false`), then runs `prepare_testflight` (`IOS_MODE=prepare_only`, `IOS_SYNC_LISTING=false`, `IOS_SYNC_SCREENSHOTS=false`, `IOS_WAIT_FOR_BUILD_SECONDS=900`) to wait for Apple `VALID` processing and populate TestFlight **"What to Test"** automatically.

### How to Monitor Stage 2
1. Wait with a one-shot timer (e.g., `schedule` tool `DurationSeconds: 180`–`300`, never shell `sleep`) and check unauthenticated workflow status:
   - `GET https://api.github.com/repos/sokoloff06/bikespotnyc/actions/workflows/android_build.yml/runs?per_page=3`
   - `GET https://api.github.com/repos/sokoloff06/bikespotnyc/actions/workflows/ios_build.yml/runs?per_page=3`
2. Verify iOS TestFlight build processing via `app-store-connect` MCP `list_builds` (`appId: "6753570808"`), waiting until build `N` reaches `processingState: "VALID"`.
   - Note: App Store Connect warning `90725` (`iOS 26.2 SDK` / April 2027 `iOS 27 SDK` advance notice) is non-blocking.

---

## Stage 3: `store info` (Pre-Testing Metadata Setup)

Populate or update store/testing metadata **before** user testing without submitting iOS to Apple Review or promoting Android to production:

- **Android:**
  - `distribution/whatsnew/whatsnew-en-US` is already uploaded to the `internal` release during Stage 2.
  - If release notes, store descriptions (`distribution/store_listing/en-US.json`), or Play screenshots (`distribution/screenshots/en-US/android/`) need syncing before testing without rebuilding, dispatch [`play_promote_production.yml`](../.github/workflows/play_promote_production.yml) on `master` with `track=internal` (`sync_listing=true`, `sync_screenshots=true` by default; SHA-256 skip if unchanged).
- **iOS (required so TestFlight & the App Store draft are ready):**
  - Dispatch [`ios_appstore_release.yml`](../.github/workflows/ios_appstore_release.yml) on `master` with **`mode=prepare_only`**.
  - [scripts/submit_ios_production.py](../scripts/submit_ios_production.py) automatically:
    1. Creates/updates App Store version `X.Y.Z` (`PREPARE_FOR_SUBMISSION`, `releaseType: AFTER_APPROVAL`).
    2. Syncs `description`, `keywords`, `promotionalText` (from `distribution/store_listing/en-US.json` when `sync_listing=true`), `whatsNew`, and fallback `supportUrl`/`marketingUrl`, plus `appInfoLocalizations.subtitle` on editable `appInfo`.
    3. Syncs iPhone (`APP_IPHONE_67`) & iPad (`APP_IPAD_PRO_3GEN_129`) screenshots from `distribution/screenshots/en-US/ios/` when `sync_screenshots=true` (MD5 checksum idempotent skip; uploads & polls `COMPLETE` before removing old screenshots so sets are never left empty).
    4. Attaches `VALID` build `N` (setting `usesNonExemptEncryption=false` if missing).
    5. Sets TestFlight **"What to Test"** via `/v1/betaBuildLocalizations`.
    6. Updates `appStoreReviewDetail` (contact info carried from the live version + `reviewNotes`).
    7. Patches Apple's November 2026 mandatory `4+` `ageRatingDeclaration` booleans (`datingAndRelationships`, `sharedLocation`, `socialMedia`, `socialMediaAgeRestricted` -> `false`) so Stage 5 will not fail with HTTP `409`.
    8. Exits cleanly **without** creating/submitting a `reviewSubmission`.

---

## Stage 4: `testing` (User Sign-Off Gate)

**Stop and notify the user** that Google Play `internal` (`versionCode N`) and TestFlight (`X.Y.Z (N)`) are ready with store info populated.

Do **not** merge to `master` or promote to production until the user confirms testing passed and asks to release/promote.

---

## Stage 5: Merge `develop -> master` & `promote` as Separate CI Run (Zero Binary Rebuilds)

First promote the tested `develop` commit to `master` (`--no-ff` merge). Because `android_build.yml` and `ios_build.yml` trigger on `test/*` tags (not `master` pushes), merging to `master` produces **zero duplicate binary rebuilds**.

> **CRITICAL GUARDRAILS:**
> - **Never** create empty commits, metadata commits, or version bumps during promotion.
> - **Never** re-run `android_build.yml` or `ios_build.yml` (never rebuild tested binaries).
> - Both `play-console` and `app-store-connect` MCP servers are **read-only locally**—store mutations execute via `workflow_dispatch` on `ubuntu-latest` (`~25s`) using repository GitHub Secrets.

Dispatch both promotion workflows against `--ref master`:

| Platform | Workflow | Key Inputs (`workflow_dispatch` on `master`) |
| :--- | :--- | :--- |
| **Android (Google Play `production`)** | [`play_promote_production.yml`](../.github/workflows/play_promote_production.yml) | `track=production`, `sync_listing=true`, `sync_screenshots=true` (promotes `versionCode` + syncs listing copy & `phoneScreenshots` in one committed Play edit) |
| **iOS (App Store Review `WAITING_FOR_REVIEW`)** | [`ios_appstore_release.yml`](../.github/workflows/ios_appstore_release.yml) | `mode=submit_for_review`, `sync_listing=true`, `sync_screenshots=true` (syncs `description`/`subtitle`/`keywords`/`promotionalText` + iPhone/iPad screenshots, attaches `VALID` build `N`, & submits with `releaseType: AFTER_APPROVAL`) |

### Option A — GitHub CLI (`gh`) (if authenticated locally)
```sh
gh workflow run play_promote_production.yml --ref master -f track=production
gh workflow run ios_appstore_release.yml --ref master -f mode=submit_for_review
```

### Option B — GitHub REST API (`$GITHUB_TOKEN` with `actions:write`, never log token)
```sh
curl -fsS -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $GITHUB_TOKEN" \
  https://api.github.com/repos/sokoloff06/bikespotnyc/actions/workflows/play_promote_production.yml/dispatches \
  -d '{"ref":"master","inputs":{"track":"production"}}'

curl -fsS -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $GITHUB_TOKEN" \
  https://api.github.com/repos/sokoloff06/bikespotnyc/actions/workflows/ios_appstore_release.yml/dispatches \
  -d '{"ref":"master","inputs":{"mode":"submit_for_review"}}'
```

### Option C — GitHub Actions UI Fallback (when neither `gh` nor `$GITHUB_TOKEN` is configured locally)
Ask the user to click **Run workflow** -> **Use workflow from `master`** on:
1. `https://github.com/sokoloff06/bikespotnyc/actions/workflows/play_promote_production.yml` (`track: production`)
2. `https://github.com/sokoloff06/bikespotnyc/actions/workflows/ios_appstore_release.yml` (`mode: submit_for_review`)

### How to Verify Stage 5
Since raw `/actions/runs/{id}/logs` return HTTP `403` without admin auth on public repos, inspect the single-line `::notice::` / `::error::` workflow annotations emitted by our scripts:
1. `GET https://api.github.com/repos/sokoloff06/bikespotnyc/actions/workflows/<workflow_file>/runs?per_page=3` -> find latest `id`.
2. `GET https://api.github.com/repos/sokoloff06/bikespotnyc/actions/runs/<run_id>/jobs` -> get `jobs[0].id`.
3. `GET https://api.github.com/repos/sokoloff06/bikespotnyc/check-runs/<job_id>/annotations`:
   - Play Promotion expects: `Google Play production release committed: versionCode=<N> (<X.Y.Z>) status=completed`
   - iOS Submission expects: `Submitted reviewSubmission <id>; state=WAITING_FOR_REVIEW`
4. Cross-verify iOS via `app-store-connect` MCP `list_app_store_versions` (`appId: "6753570808"`) -> confirm `X.Y.Z` shows `"appStoreState": "WAITING_FOR_REVIEW"`.

### Stage 5b: Activate Pending Firebase Remote Config Experiments (`remoteconfig.template.json`)
Whenever a release ships new Remote Config–gated features or A/B experiments, keep them set to a **100% deterministic test/review-safe default** during internal/TestFlight testing (`Stages 2–4`) and tag their `description` in [`remoteconfig.template.json`](../remoteconfig.template.json) with `[PENDING PROD EXPERIMENT vX.Y.Z]`.

When promoting `vX.Y.Z` to production:
1. **Audit Pending Experiments:** Check [`remoteconfig.template.json`](../remoteconfig.template.json), `docs/specs/*.md`, and [`docs/roadmap.md`](./roadmap.md) for any `[PENDING PROD EXPERIMENT]` entries targeting `vX.Y.Z`.
2. **Respect Apple App Review Determinism:**
   - If a pending experiment alters an App Review–inspected system prompt (e.g., iOS ATT `att_prompt_variant`), keep `100%` `"after_location"` live while iOS `vX.Y.Z` is `WAITING_FOR_REVIEW` / `IN_REVIEW` so Apple reviewers deterministically encounter the prompt on first launch, and deploy the multi-arm percentile split as soon as iOS transitions to **`READY_FOR_SALE`**.
   - Non-review-sensitive experiments can be activated immediately alongside Stage 5 promotion.
3. **Validate, Confirm & Publish Live:**
   - Update `remoteconfig.template.json` in an isolated worktree (`/tmp/bikespotnyc-wt-rc-<X.Y.Z>`).
   - Dry-run against Firebase: `firebase deploy --only remoteconfig --dry-run --project bikespot-nyc`
   - Show the exact diff/splits to the user and obtain explicit confirmation before deploying live.
   - Publish live: `firebase deploy --only remoteconfig --project bikespot-nyc`
   - Verify active template version: `firebase remoteconfig:versions:list --project bikespot-nyc`
   - Commit & merge `remoteconfig.template.json` (and updated spec/roadmap statuses) to `develop`. *(Updating `remoteconfig.template.json` never triggers `android_build.yml` or `ios_build.yml` binary rebuilds.)*

---

## CI/CD & Secrets Reference

| Component | Path | Purpose | Required GitHub Secret Names |
| :--- | :--- | :--- | :--- |
| Android Build + Internal Deploy | [`.github/workflows/android_build.yml`](../.github/workflows/android_build.yml) | Test, build `.aab`, publish to Play `internal` | `GOOGLE_SERVICES_JSON`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEYALIAS_NAME`, `ANDROID_KEYALIAS_PASS`, `API_KEYS_JSON_BASE64`, `DEPLOY_SERVICE_ACCOUNT_JSON` |
| Play Store Promotion | [`.github/workflows/play_promote_production.yml`](../.github/workflows/play_promote_production.yml) + [`scripts/promote_play_production.py`](../scripts/promote_play_production.py) | `workflow_dispatch`-only Play `production` / `internal` promotion | `DEPLOY_SERVICE_ACCOUNT_JSON` |
| iOS Build + TestFlight Upload | [`.github/workflows/ios_build.yml`](../.github/workflows/ios_build.yml) + [`ios/Runner/ExportOptions.plist`](../ios/Runner/ExportOptions.plist) | Test, `--no-codesign` archive, Cloud-Sign, upload to TestFlight | `GOOGLE_SERVICE_INFO_PLIST_BASE64`, `API_KEYS_JSON_BASE64`, `APP_STORE_CONNECT_API_KEY_P8`, `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` |
| iOS Store Prep & Review Submit | [`.github/workflows/ios_appstore_release.yml`](../.github/workflows/ios_appstore_release.yml) + [`scripts/submit_ios_production.py`](../scripts/submit_ios_production.py) | `workflow_dispatch`-only `prepare_only` or `submit_for_review` | `APP_STORE_CONNECT_API_KEY_P8`, `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` |
| Release Metadata Defaults | [`distribution/play_release.json`](../distribution/play_release.json), [`distribution/ios_release.json`](../distribution/ios_release.json), [`distribution/whatsnew/whatsnew-en-US`](../distribution/whatsnew/whatsnew-en-US) | Version, build, release notes (`<=500` chars), review instructions | *(none — tracked in Git)* |
| Store Copy & Screenshots | [`distribution/store_listing/en-US.json`](../distribution/store_listing/en-US.json), `distribution/screenshots/en-US/` + [`scripts/capture_store_screenshots.py`](../scripts/capture_store_screenshots.py) | Store descriptions, keywords, subtitle & 12 opaque RGB PNG screenshots refreshed on UI updates | *(none — tracked in Git)* |
