# BikeSpotNYC Canonical 5-Stage Release Flow

This runbook defines the exact, repeatable release lifecycle for **BikeSpotNYC** (`com.visokolov.bikespotnyc`, Apple App ID `6753570808`). Every release follows the same 5 stages so tested internal/TestFlight binaries promote to production **in separate CI runs with zero extra commits, merges, or binary rebuilds**.

```mermaid
flowchart LR
  S1["1. develop -> master"] --> S2["2. internal track<br/>(Play Internal & TestFlight)"]
  S2 --> S3["3. store info<br/>(workflow_dispatch prepare_only / internal)"]
  S3 --> S4["4. testing<br/>(User verification gate)"]
  S4 --> S5["5. promote via separate CI run<br/>(workflow_dispatch, 0 new commits)"]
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

### 3. Run Mandatory Quality Checks
Inside `/tmp/bikespotnyc-wt-release-<X.Y.Z>`:
```sh
/Users/homac/dev/flutter/bin/flutter analyze
/Users/homac/dev/flutter/bin/flutter test
```
Do not proceed until `flutter analyze` reports `No issues found!` and all automated tests pass (`All tests passed!`).

---

## Stage 1: `develop -> master`

Commit explicit file paths only (`git add <file1> <file2> ...`), merge `--no-ff` into `develop`, and promote `origin/develop` (`--no-ff`) into `master` (**production branch is `master`, not `main`**):

```sh
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> commit -m "chore(release): prepare vX.Y.Z+N"
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> fetch origin
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> checkout --detach origin/develop
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> merge --no-ff release/<X.Y.Z> -m "Merge branch 'release/<X.Y.Z>' into develop"
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> push origin HEAD:develop

git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> checkout master
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> pull --ff-only origin master
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> merge --no-ff origin/develop -m "Merge branch 'develop' into master"
git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> push origin master

git -C /tmp/bikespotnyc-wt-release-<X.Y.Z> branch -d release/<X.Y.Z>
git -C /Users/homac/bikespotnyc worktree remove /tmp/bikespotnyc-wt-release-<X.Y.Z>
git -C /Users/homac/bikespotnyc fetch origin
git -C /Users/homac/bikespotnyc merge --ff-only origin/develop
```

Pushing `master` triggers **only** the binary build workflows (`android_build.yml` and `ios_build.yml`). Production promotion workflows (`play_promote_production.yml` and `ios_appstore_release.yml`) are **`workflow_dispatch`-only** and will **never** run automatically on push.

---

## Stage 2: `internal track` (Play Internal & TestFlight)

Both CI build workflows run in parallel on `master`:
- **Android ([.github/workflows/android_build.yml](../.github/workflows/android_build.yml), `ubuntu-latest`):**
  - Runs `flutter pub get`, `flutter analyze`, `flutter test`, builds a signed release `.aab`, extracts `releaseName` from `pubspec.yaml`, and uploads to Google Play's **`internal`** track (`status: completed`, `whatsNewDirectory: distribution/whatsnew`).
- **iOS ([.github/workflows/ios_build.yml](../.github/workflows/ios_build.yml), `macos-15`, Xcode `26.3`):**
  - Runs `flutter analyze`, `flutter test`, activates `flutterfire_cli`, builds `flutter build ipa --release --no-codesign`, strips unbound `arm64-apple` ad-hoc signatures from embedded `.framework`s via `codesign --remove-signature`, and Cloud-Signs/uploads to **TestFlight** (`ITSAppUsesNonExemptEncryption = false` enables 1-click internal testing).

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
  - If release notes need adjusting for testing without rebuilding or committing, dispatch [`play_promote_production.yml`](../.github/workflows/play_promote_production.yml) on `master` with `track=internal` and `whats_new="<updated <=500 chars>"`.
- **iOS (required so TestFlight & the App Store draft are ready):**
  - Dispatch [`ios_appstore_release.yml`](../.github/workflows/ios_appstore_release.yml) on `master` with **`mode=prepare_only`**.
  - [scripts/submit_ios_production.py](../scripts/submit_ios_production.py) automatically:
    1. Creates/updates App Store version `X.Y.Z` (`PREPARE_FOR_SUBMISSION`, `releaseType: AFTER_APPROVAL`).
    2. Copies listing fields (`description`, `keywords`, `supportUrl`, `marketingUrl`) from `READY_FOR_SALE` and sets `whatsNew`.
    3. Attaches `VALID` build `N` (setting `usesNonExemptEncryption=false` if missing).
    4. Sets TestFlight **"What to Test"** via `/v1/betaBuildLocalizations`.
    5. Updates `appStoreReviewDetail` (contact info carried from the live version + `reviewNotes`).
    6. Patches Apple's November 2026 mandatory `4+` `ageRatingDeclaration` booleans (`datingAndRelationships`, `sharedLocation`, `socialMedia`, `socialMediaAgeRestricted` -> `false`) so Stage 5 will not fail with HTTP `409`.
    7. Exits cleanly **without** creating/submitting a `reviewSubmission`.

---

## Stage 4: `testing` (User Sign-Off Gate)

**Stop and notify the user** that Google Play `internal` (`versionCode N`) and TestFlight (`X.Y.Z (N)`) are ready with store info populated.

Do **not** promote to production until the user confirms testing passed and asks to release/promote.

---

## Stage 5: `promote` as Separate CI Run (Zero New Commits/Merges)

> **CRITICAL GUARDRAILS:**
> - **Never** create empty commits, metadata commits, version bumps, or new merges to trigger promotion.
> - **Never** re-run `android_build.yml` or `ios_build.yml` (never rebuild tested binaries).
> - Both `play-console` and `app-store-connect` MCP servers are **read-only locally**—store mutations execute via `workflow_dispatch` on `ubuntu-latest` (`~25s`) using repository GitHub Secrets.

Dispatch both promotion workflows against `--ref master`:

| Platform | Workflow | Key Inputs (`workflow_dispatch` on `master`) |
| :--- | :--- | :--- |
| **Android (Google Play `production`)** | [`play_promote_production.yml`](../.github/workflows/play_promote_production.yml) | `track=production` (defaults `version_code`/`release_name` from `pubspec.yaml` / `distribution/play_release.json`, `whats_new` from `distribution/whatsnew/whatsnew-en-US`) |
| **iOS (App Store Review `WAITING_FOR_REVIEW`)** | [`ios_appstore_release.yml`](../.github/workflows/ios_appstore_release.yml) | `mode=submit_for_review` (attaches existing `VALID` build `N` & submits with `releaseType: AFTER_APPROVAL`) |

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

---

## CI/CD & Secrets Reference

| Component | Path | Purpose | Required GitHub Secret Names |
| :--- | :--- | :--- | :--- |
| Android Build + Internal Deploy | [`.github/workflows/android_build.yml`](../.github/workflows/android_build.yml) | Test, build `.aab`, publish to Play `internal` | `GOOGLE_SERVICES_JSON`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEYALIAS_NAME`, `ANDROID_KEYALIAS_PASS`, `API_KEYS_JSON_BASE64`, `DEPLOY_SERVICE_ACCOUNT_JSON` |
| Play Store Promotion | [`.github/workflows/play_promote_production.yml`](../.github/workflows/play_promote_production.yml) + [`scripts/promote_play_production.py`](../scripts/promote_play_production.py) | `workflow_dispatch`-only Play `production` / `internal` promotion | `DEPLOY_SERVICE_ACCOUNT_JSON` |
| iOS Build + TestFlight Upload | [`.github/workflows/ios_build.yml`](../.github/workflows/ios_build.yml) + [`ios/Runner/ExportOptions.plist`](../ios/Runner/ExportOptions.plist) | Test, `--no-codesign` archive, Cloud-Sign, upload to TestFlight | `GOOGLE_SERVICE_INFO_PLIST_BASE64`, `API_KEYS_JSON_BASE64`, `APP_STORE_CONNECT_API_KEY_P8`, `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` |
| iOS Store Prep & Review Submit | [`.github/workflows/ios_appstore_release.yml`](../.github/workflows/ios_appstore_release.yml) + [`scripts/submit_ios_production.py`](../scripts/submit_ios_production.py) | `workflow_dispatch`-only `prepare_only` or `submit_for_review` | `APP_STORE_CONNECT_API_KEY_P8`, `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` |
| Release Metadata Defaults | [`distribution/play_release.json`](../distribution/play_release.json), [`distribution/ios_release.json`](../distribution/ios_release.json), [`distribution/whatsnew/whatsnew-en-US`](../distribution/whatsnew/whatsnew-en-US) | Version, build, release notes (`<=500` chars), review instructions | *(none — tracked in Git)* |
