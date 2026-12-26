---
name: bikespot-release
description: >-
  Canonical 5-stage develop-first release and zero-rebuild CI/CD promotion playbook
  for BikeSpotNYC (prep on develop -> test/* tag to Play internal/TestFlight + auto
  What to Test -> store info -> testing -> merge develop to master & workflow_dispatch
  promotion). Activate whenever preparing a release, bumping pubspec.yaml versions,
  shipping test builds from develop, populating Play/App Store metadata, or promoting
  tested builds to production.
---

# BikeSpotNYC 5-Stage Release Playbook

Follow [docs/release-flow.md](../../../docs/release-flow.md) as the complete step-by-step runbook. Always reproduce this exact 5-stage flow on the first attempt without extra commits, merges, or rebuilds:

1. **Pre-Release Prep (on `develop` in `/tmp/bikespotnyc-wt-release-<X.Y.Z>`):**
   - Check highest build numbers via `app-store-connect` MCP `list_builds` (`appId: "6753570808"`), Play Console, and `pubspec.yaml`.
   - Bump `+N` above all stores in `pubspec.yaml`; avoid bumping `X.Y.Z` across TestFlight iterations for an unreleased version (avoids External Beta App Review).
   - **Refresh `assets/spots.geojson`** from live NYC Open Data (`592z-n7dk.geojson`) on every release so offline cold starts ship fresh data.
   - Stage `pubspec.yaml`, `distribution/whatsnew/whatsnew-en-US` (`<= 500` chars), `distribution/play_release.json`, `distribution/ios_release.json` (`"buildId": ""`), and doc version strings on `develop`.
   - **UI-change gate (before production promotion):** Whenever the release introduces or updates visible UI elements, run `python3 scripts/capture_store_screenshots.py --platform all --repo-root <wt> --api-keys /Users/homac/bikespotnyc/api_keys.json`, visually inspect `distribution/screenshots/en-US/**`, update `distribution/store_listing/en-US.json`, run `python3 scripts/test_store_release_scripts.py`, and commit them on `develop`.
   - Verify `dart analyze`, `flutter test`, and `python3 scripts/test_store_release_scripts.py` pass.
   - **Pre-Release Remote Config Check:** Keep any newly introduced feature/prompt flags in `remoteconfig.template.json` at a **100% deterministic test & App Review–safe value** (e.g. `att_prompt_variant = "after_location"`, tagged `[PENDING PROD EXPERIMENT vX.Y.Z]` in `description`) during internal/TestFlight testing and Apple App Review so testers and reviewers never hit random control/deferred arms.
2. **Stage 1 (Test tracks from `develop` via `test/*` tag):**
   - Merge `--no-ff` into `develop` (detached `origin/develop`). **Do NOT merge to `master` yet.**
   - Tag and push `test/X.Y.Z-bN` (or trigger `workflow_dispatch` on `develop`). `android_build.yml` uploads Play `internal`, and `ios_build.yml` uploads TestFlight and runs `prepare_testflight` (`IOS_MODE=prepare_only`, `IOS_SYNC_LISTING=false`, `IOS_SYNC_SCREENSHOTS=false`, `IOS_WAIT_FOR_BUILD_SECONDS=900`) to automatically set TestFlight `"What to Test"`.
   - `master` pushes no longer auto-trigger binary rebuilds/uploads; PRs to `master` run analyze/tests/build only.
3. **Stage 2 (`internal track` monitoring):**
   - Wait with timers (`schedule`, never shell `sleep`) for `android_build.yml` (Google Play `internal`) and `ios_build.yml` (TestFlight + `prepare_testflight`) to succeed, and confirm iOS build `N` is `VALID` via `list_builds`.
4. **Stage 3 (`store info` — optional full listing/screenshot prep):**
   - Android: `whatsnew-en-US` is already on `internal` (use `play_promote_production.yml` `workflow_dispatch` `track=internal` to sync listing/screenshots or adjust notes without rebuilding).
   - iOS: TestFlight `"What to Test"` is already populated automatically by `prepare_testflight`. Dispatch `ios_appstore_release.yml` with **`mode=prepare_only`** when ready to sync full listing copy (`distribution/store_listing/en-US.json`) and screenshots (`distribution/screenshots/en-US/ios/`) into App Store Connect.
5. **Stage 4 (`testing`):**
   - Pause and wait for the user to confirm internal/TestFlight testing passed.
6. **Stage 5 (Merge `develop -> master` with 0 rebuilds, then `promote` via separate CI run):**
   - Merge tested `origin/develop` `--no-ff` into `master` (triggers **zero** binary rebuilds).
   - **Never** re-run build workflows or bump versions during promotion.
   - Dispatch on `--ref master`:
     - `play_promote_production.yml` with `track=production` (`sync_listing=true`, `sync_screenshots=true`)
     - `ios_appstore_release.yml` with `mode=submit_for_review` (`sync_listing=true`, `sync_screenshots=true`)
   - Use `gh workflow run`, `curl ... /dispatches` (with `$GITHUB_TOKEN`), or ask the user to trigger **Run workflow** in GitHub Actions UI if no GitHub auth exists locally.
   - Verify completion via `/check-runs/<job_id>/annotations` and `app-store-connect` MCP `list_app_store_versions` (`WAITING_FOR_REVIEW`).
7. **Stage 5b (`remote config experiments` — activate pending prod experiments):**
   - Audit `remoteconfig.template.json`, `docs/specs/*.md`, and `docs/roadmap.md` for any **`[PENDING PROD EXPERIMENT]`** entries queued for the version being released to production.
   - **App Store Review Determinism Guardrail:** For iOS App Review–inspected prompts (such as iOS ATT `att_prompt_variant`), keep the `100%` deterministic first-launch default live while `X.Y.Z` is `WAITING_FOR_REVIEW` / `IN_REVIEW`, and activate the multi-arm percentile split once iOS reaches `READY_FOR_SALE` (or scope the condition to already-approved versions). For non-review-sensitive or Android experiments, activate during Stage 5 promotion.
   - Update `remoteconfig.template.json` in an isolated worktree, validate via `firebase deploy --only remoteconfig --dry-run --project bikespot-nyc`, obtain explicit user confirmation, deploy live via `firebase deploy --only remoteconfig --project bikespot-nyc`, verify via `firebase remoteconfig:versions:list --project bikespot-nyc`, and merge the updated `remoteconfig.template.json` to `develop` (touching `remoteconfig.template.json` never triggers binary rebuilds).

## Release Notes Voice (Friendly Indie Style)
- **Solo indie NYC cyclist voice:** Write warmly and directly (`"I"`, `"you"`, plain text, friendly opener and sign-off like `"Safe rides out there!"`). Avoid corporate boilerplate or *"Bug fixes and performance improvements"*.
- **Rider benefits only:** Translate changes into real NYC riding moments (instant map load underground/offline, clearer curb-side readability in dark mode). **Never** mention **conversion tracking, ad measurement, attribution, analytics, A/B tests, Remote Config**, or internal SDK/code plumbing in public release notes.
- **Store limits & approval:** Keep `distribution/whatsnew/whatsnew-en-US` strictly `<= 500` characters (sync the same friendly notes to `distribution/ios_release.json` `"whatsNew"`), and present the drafted copy with exact character count to the user for approval before releasing or updating store notes.
