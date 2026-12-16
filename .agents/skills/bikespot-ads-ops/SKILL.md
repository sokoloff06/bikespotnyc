---
name: bikespot-ads-ops
description: >-
  Operational safety guardrails and dry-run mutation workflow for BikeSpotNYC
  Google Ads account 9831047929 (MCC 1419337943). Always use before proposing,
  validating, or applying any conversion action, bid, budget, targeting, or ad asset change.
---

# BikeSpotNYC Google Ads Operations Safety Playbook

## Tool Capabilities & Access Reality

- **Installed `google-ads` MCP (`launch_google_ads_mcp.py` -> `google-ads-mcp`):** **Read-only** (`customers_list_accessible_customers`, `metadata_get_resource_metadata`, `search_search`). It cannot mutate campaigns, bids, budgets, conversions, or assets.
- **Account Roles:**
  - Client `customer_id`: `9831047929` (`[DaD]sokolovv`, `USD`, `America/Los_Angeles`).
  - Manager `login_customer_id`: `1419337943` (`sokoloff06@gmail.com` holds `ADMIN` access; Explorer access active on Cloud project `bikespot-nyc` / `557379891934`).
- **Google Ads-Only & Dollar-a-Day (`[DaD]`) Model:** Google Ads is BikeSpotNYC's **only** paid acquisition channel. Account `9831047929` (`[DaD]sokolovv`) operates under an **actual account spend cap of `$1.00/day`**; individual campaign daily budgets (`$50/d` Android `23082239735`, `$100/d` iOS `23244581198`) are **not** literal daily spend caps — they function strictly as **relative algorithmic priority weights** competing for a share of the `$1.00/day` cap.
- **Shared MCC Ownership Gotcha:** Cross-account Firebase conversions (`7341254314`, `7375421225`, `7446051533`, `7446237288`) have `conversion_action.owner_customer = "customers/1419337943"`, whereas account-local actions (`7328798332`, `7375421216`) belong to `customers/9831047929`. Always query `conversion_action.owner_customer` via `search_search` before mutating.

## Mandatory 2-Step Change Workflow

Never mutate live Google Ads state directly. Every write **must** pass **Dry-Run -> Explicit User Approval -> Apply & Read-Back**:

1. **Step 1 — Dry-Run Validation (Choose Path A or B):**
   - **Path A (Google Ads API `validate_only=True`):** Run Python from `/Users/homac/.local/share/uv/tools/google-ads-mcp/bin/python` using `/Users/homac/.config/bikespot-mcp/google-ads.yaml` and `/Users/homac/.config/bikespot-mcp/google-ads-adc.json` (`use_proto_plus=True`, never printing `developer_token`, `client_secret`, or `refresh_token`) with `request.validate_only = True`. Confirm zero `GoogleAdsException` errors before surfacing to the user.
   - **Path B (Google Ads Editor Bulk CSV Diff):** For asset/copy/bid changes done manually in UI or Ads Editor, produce a markdown before/after table + bulk CSV diff with exact character counts (`Headline <= 30` chars, `Description <= 90` chars).
2. **Step 2 — Explicit User Approval:** Show exact resource names, `owner_customer`, current vs. target values, daily budget/spend exposure, and rollback steps. Wait for explicit user confirmation.
3. **Step 3 — Apply & Post-Mutation Read-Back:** Execute (`validate_only = False` or confirm manual UI/Editor import), then run `search_search` via the read-only `google-ads` MCP to verify live state and refresh [baseline-snapshot.md](../bikespot-growth/references/baseline-snapshot.md).

## Hard Safety Guardrails (Caps & Rules)

- **Google Ads Only:** BikeSpotNYC promotes exclusively in Google Ads (`9831047929` / MCC `1419337943`). Never propose any non-Google paid ad network.
- **Never Stop / Pause Active Campaigns:** Never pause, stop, or remove active campaigns (`23082239735` `Bikes - Android ACi`, `23244581198` `Bikes - iOS ACi`). Already-paused `23847787387` remains untouched unless explicitly verified with the user.
- **`$1.00/Day` Account Cap, Priority-Weight Budgets & 100% User Verification:** Actual account spend is capped at **`$1.00/day`** (`[DaD]`), while nominal campaign daily budgets (`$50/d` Android `23082239735`, `$100/d` iOS `23244581198`) act solely as **relative algorithmic priority weights** (do **not** cut `$50/$100` assuming they reduce spend — changing them only shifts algorithmic priority between campaigns). **No** Google Ads change (conversion actions, priority-weight budgets, bids/tCPI, suitability or negative exclusions, geo settings, or ad assets) may ever be applied without dry-run validation (`validate_only=True` or Ads Editor CSV diff) **and** explicit user verification. Keep maximum **+20% per 7-day learning period** on any user-verified priority-budget or target CPI/CPA increases.
- **Location Targeting Lock:** `positive_geo_target_type` MUST remain **`PRESENCE`** on NYC (`geoTargetConstants/1023191`), never `PRESENCE_OR_INTEREST` (fix paused `23847787387` before ever unpausing).
- **Conversion Hygiene:** Keep exactly **one** Primary `DOWNLOAD` conversion per OS (`First open`), never mark `session_start` as Primary, and never assign `PURCHASE` to free in-app events. Note: `ConversionActionService` rejects setting `status = HIDDEN` (`4`) via v26 mutate (`error_code` invalid); keep deprecated actions `ENABLED` with `primary_for_goal = False` and a clean non-`PURCHASE` `category`.
- **MMP / AppsFlyer Deduplication Lock:** Never enable both Firebase (`7341254314` `Android First open`, `7375421225` `iOS First open`) and AppsFlyer (`THIRD_PARTY_APP_ANALYTICS_*`) install or in-app actions as simultaneous `Primary` (`primary_for_goal = true`) conversions in `9831047929` or MCC `1419337943`. Any AppsFlyer Google Ads postbacks must remain `Secondary` (`primary_for_goal = false`, category `DOWNLOAD` or `ENGAGEMENT`, never `PURCHASE`) unless executing a user-approved atomic `validate_only=True` cutover after `>=14` days of `<10%` count parity (see [docs/specs/appsflyer-attribution.md](../../../docs/specs/appsflyer-attribution.md)).

## Pre-Validated `P0` Ads Backlog (Awaiting User Verification)

Verified with `ConversionActionService.mutate_conversion_actions(validate_only=True)` on `2026-12-16` — **apply only after explicit user verification**:

- **`P0.1` Deduplicate Android Install Goals:**
  - Update `customers/9831047929/conversionActions/7328798332` (`Install`, `GOOGLE_PLAY_DOWNLOAD`): `primary_for_goal: true -> false`.
  - Leave `customers/1419337943/conversionActions/7341254314` (`Android First open`) as sole Primary Android goal.
- **`P0.2` Clean Up Misclassified iOS `PURCHASE` Goals:**
  - Update `customers/9831047929/conversionActions/7375421216` (`iOS session_start`): `primary_for_goal: true -> false`, `category: PURCHASE -> PAGE_VIEW`.
  - Update `customers/1419337943/conversionActions/7446051533` (`iOS navigation`): `primary_for_goal: true -> false`, `category: PURCHASE -> ENGAGEMENT`.
  - Optional: Enable `customers/1419337943/conversionActions/7446237288` (`Android navigation`) as `ENABLED`, `primary_for_goal: false`, `category: ENGAGEMENT` for symmetric reporting.
- **`MKT-P0-1..5` Manual / Ads Editor Marketer Actions (Verify Every Change with User First):**
  1. **Curb AdMob (`CONTENT`) Waste While Preserving Priority Weights (`MKT-P0-1`, `MKT-P0-2`):** Keep `23082239735` active (`ENABLED`) on `Android First open` (`MAXIMIZE_CONVERSIONS`); do **not** cut its nominal `$50/d` priority budget (cutting it would only demote Android algorithmic priority vs. `$100/d` campaigns under the `$1/day` cap). Present account-level **Content Suitability** exclusions (parked domains, mobile game categories/top non-converting app placements) and any optional tCPI test for **explicit user verification** before applying.
  2. **Rehabilitate Active iOS Campaign `23244581198` (`MKT-P0-3`, `MKT-P0-4`):** Keep `23244581198` active (`ENABLED`) — **do not pause or stop it**. Restore its signal loop via user-verified `P0.2` (removing phantom `PURCHASE` goals), `DEV-P0-1` (`GoogleAdsOnDeviceConversion` linker fix in iOS `1.2.0`), and GA4 `bikespotnyc (ios)` SKAdNetwork mapping verification (`1`=`first_open`, `2`=`navigation`); optionally review Android (`$50/d`) vs. iOS (`$100/d`) priority weights with the user without stopping either campaign.
  3. **Fix Ad Copy (`MKT-P0-5` — Verify Asset Diff with User First):** Keep active campaigns running; after user verification of the before/after asset table, replace headline `"Find Free Parking Near You"` (`$53.82`, car-driver bait), description `"My App Allows Users..."` (`$57.61`), and `"aaa"` (`358208972276` on paused `#2`), and add cyclist-explicit headlines (`<=30` chars: `NYC Bike Rack & Corral Map`, `36,800+ Free NYC Bike Racks`, `Find NYC Bike Racks Fast`, `Lock Your Bike Near Any Block`, `Free Offline NYC Bike Parking`), cyclist descriptions (`<=90` chars), and a **9:16 vertical** 15s demo video.
