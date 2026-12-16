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
- **Shared MCC Ownership Gotcha:** Cross-account Firebase conversions (`7341254314`, `7375421225`, `7446051533`, `7446237288`) have `conversion_action.owner_customer = "customers/1419337943"`, whereas account-local actions (`7328798332`, `7375421216`) belong to `customers/9831047929`. Always query `conversion_action.owner_customer` via `search_search` before mutating.

## Mandatory 2-Step Change Workflow

Never mutate live Google Ads state directly. Every write **must** pass **Dry-Run -> Explicit User Approval -> Apply & Read-Back**:

1. **Step 1 — Dry-Run Validation (Choose Path A or B):**
   - **Path A (Google Ads API `validate_only=True`):** Run Python from `/Users/homac/.local/share/uv/tools/google-ads-mcp/bin/python` using `/Users/homac/.config/bikespot-mcp/google-ads.yaml` and `/Users/homac/.config/bikespot-mcp/google-ads-adc.json` (`use_proto_plus=True`, never printing `developer_token`, `client_secret`, or `refresh_token`) with `request.validate_only = True`. Confirm zero `GoogleAdsException` errors before surfacing to the user.
   - **Path B (Google Ads Editor Bulk CSV Diff):** For asset/copy/bid changes done manually in UI or Ads Editor, produce a markdown before/after table + bulk CSV diff with exact character counts (`Headline <= 30` chars, `Description <= 90` chars).
2. **Step 2 — Explicit User Approval:** Show exact resource names, `owner_customer`, current vs. target values, daily budget/spend exposure, and rollback steps. Wait for explicit user confirmation.
3. **Step 3 — Apply & Post-Mutation Read-Back:** Execute (`validate_only = False` or confirm manual UI/Editor import), then run `search_search` via the read-only `google-ads` MCP to verify live state and refresh [baseline-snapshot.md](../bikespot-growth/references/baseline-snapshot.md).

## Hard Safety Guardrails (Caps & Rules)

- **Daily Budget Caps:** Maximum **\$15.00/day** per campaign and **\$25.00/day** combined across all BikeSpotNYC campaigns unless the user explicitly approves a higher cap. *(Legacy campaigns `23082239735` at \$50/day and `23244581198` at \$100/day should be lowered toward `$10/day` or paused.)*
- **Ramp / Step Cap:** Maximum **+20% per 7-day learning period** on daily budgets or target CPI/CPA increases (decreases, pauses, and negative exclusions are allowed anytime).
- **Location Targeting Lock:** `positive_geo_target_type` MUST remain **`PRESENCE`** on NYC (`geoTargetConstants/1023191`), never `PRESENCE_OR_INTEREST` (fix paused `23847787387` before ever unpausing).
- **Conversion Hygiene:** Keep exactly **one** Primary `DOWNLOAD` conversion per OS (`First open`), never mark `session_start` as Primary, and never assign `PURCHASE` to free in-app events. Note: `ConversionActionService` rejects setting `status = HIDDEN` (`4`) via v26 mutate (`error_code` invalid); keep deprecated actions `ENABLED` with `primary_for_goal = False` and a clean non-`PURCHASE` `category`.
- **MMP / AppsFlyer Deduplication Lock:** Never enable both Firebase (`7341254314` `Android First open`, `7375421225` `iOS First open`) and AppsFlyer (`THIRD_PARTY_APP_ANALYTICS_*`) install or in-app actions as simultaneous `Primary` (`primary_for_goal = true`) conversions in `9831047929` or MCC `1419337943`. Any AppsFlyer Google Ads postbacks must remain `Secondary` (`primary_for_goal = false`, category `DOWNLOAD` or `ENGAGEMENT`, never `PURCHASE`) unless executing a user-approved atomic `validate_only=True` cutover after `>=14` days of `<10%` count parity (see [docs/specs/appsflyer-attribution.md](../../../docs/specs/appsflyer-attribution.md)).

## Pre-Validated `P0` Ads Backlog (Ready to Apply on User Approval)

Verified with `ConversionActionService.mutate_conversion_actions(validate_only=True)` on `2026-12-16`:

- **`P0.1` Deduplicate Android Install Goals:**
  - Update `customers/9831047929/conversionActions/7328798332` (`Install`, `GOOGLE_PLAY_DOWNLOAD`): `primary_for_goal: true -> false`.
  - Leave `customers/1419337943/conversionActions/7341254314` (`Android First open`) as sole Primary Android goal.
- **`P0.2` Clean Up Misclassified iOS `PURCHASE` Goals:**
  - Update `customers/9831047929/conversionActions/7375421216` (`iOS session_start`): `primary_for_goal: true -> false`, `category: PURCHASE -> PAGE_VIEW`.
  - Update `customers/1419337943/conversionActions/7446051533` (`iOS navigation`): `primary_for_goal: true -> false`, `category: PURCHASE -> ENGAGEMENT`.
  - Optional: Enable `customers/1419337943/conversionActions/7446237288` (`Android navigation`) as `ENABLED`, `primary_for_goal: false`, `category: ENGAGEMENT` for symmetric reporting.
- **`MKT-P0-1..5` Manual / Ads Editor Marketer Actions:**
  1. **Control AdMob (`CONTENT`) Waste (`MKT-P0-1`, `MKT-P0-2`):** After `P0.1` + 7-day `v1.1.4+13` Play crash check, lower `23082239735` cap `$50 -> $10/day`, add initial Target CPI (`$5.50`), apply account-level **Content Suitability** exclusions (parked domains, mobile game categories/top non-converting app placements), and plan transition to In-App Action optimization (`navigation`) once volume allows (`>=15`/30d).
  2. **Reallocate iOS Spend (`MKT-P0-3`, `MKT-P0-4`):** Pause or cap `23244581198` (`$10/mo`, `0` conversions in 7 months), test **Apple Search Ads** for `6753570808` in NYC metro, and verify GA4 `bikespotnyc (ios)` SKAdNetwork mapping.
  3. **Fix Ad Copy (`MKT-P0-5`):** Pause headline `"Find Free Parking Near You"` (`$53.82`, car-driver bait), description `"My App Allows Users..."` (`$57.61`), and `"aaa"` (`358208972276` on `#2`); add cyclist-explicit headlines (`<=30` chars: `NYC Bike Rack & Corral Map`, `36,800+ Free NYC Bike Racks`, `Find NYC Bike Racks Fast`, `Lock Your Bike Near Any Block`, `Free Offline NYC Bike Parking`), cyclist descriptions (`<=90` chars), and a **9:16 vertical** 15s demo video.
