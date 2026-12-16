---
name: bikespot-growth
description: >-
  Growth, analytics, ASO, and acquisition playbook for BikeSpotNYC. Activate whenever
  analyzing GA4 funnels/key events, reviewing Google Ads or store performance, or
  updating the BikeSpotNYC Baseline Metrics Snapshot and roadmap.
---

# BikeSpotNYC Growth Playbook

Use this skill when auditing acquisition, activation, retention, App Store / Google Play listings, crash vitals, or analytics event quality for **BikeSpotNYC** (`com.visokolov.bikespotnyc`).

For full metric tables, monthly breakdowns, conversion IDs, asset copy stats, and forensic notes, read [references/baseline-snapshot.md](./references/baseline-snapshot.md). For **any** Google Ads changes, also load [bikespot-ads-ops](../bikespot-ads-ops/SKILL.md).

## Canonical Account & App Identifiers

| System / MCP Server | Access Mode | Exact Identifier(s) | Notes |
| :--- | :--- | :--- | :--- |
| **GA4** (`google-analytics`) | Read-only MCP | Account: `accounts/370181221` (`bikespot-nyc`)<br>Property: `properties/507306449` (`Etc/GMT+4`, `USD`) | Linked to Ads MCC `1419337943` (`googleAdsLinks/12290392200`) & Client `9831047929` (`googleAdsLinks/12290419696`) |
| **Google Ads** (`google-ads`) | Read-only MCP (`customers_list_accessible_customers`, `metadata_get_resource_metadata`, `search_search`) | Client `customer_id`: `9831047929` (`[DaD]sokolovv`, `USD`, `America/Los_Angeles`)<br>Manager `login_customer_id`: `1419337943` | Sole paid channel; `[DaD]` account spend capped at `$1.00/day` (campaign budgets = algorithmic priority weights; never stop campaigns & verify all Ads changes with user). Active campaigns: `23082239735` (`Bikes - Android ACi`), `23244581198` (`Bikes - iOS ACi`)<br>BigQuery daily export: `bikespot-nyc:google_ads` (`ads_*_1419337943`) |
| **Google Play Console** (`play-console`) | Read-only MCP (`list_tracks`, `list_listings`, `list_reviews`, `get_vitals_freshness`, `query_crash_rate`, `query_anr_rate`, `search_error_issues`, `list_anomalies`) | Package: `com.visokolov.bikespotnyc`<br>GCS stats bucket: `pubsite_prod_9104772255134976555` | Live `1.1.4` (`versionCode 13`, `completed`) on `production` & `internal` |
| **App Store Connect** (`app-store-connect`) | Read-only MCP (`list_apps`, `get_app_metadata`, `list_builds`, `list_customer_reviews`, `list_analytics_report_requests`, `list_analytics_reports`) | App ID: `6753570808`<br>Bundle/SKU: `com.visokolov.bikespotnyc` | Live `1.1.3` (`READY_FOR_SALE`, `9` builds); `0` written reviews |
| **Firebase** (`firebase`) | Project `bikespot-nyc` (`557379891934`) | iOS App: `1:557379891934:ios:19c9ade07b92233639884f`<br>`appStoreId: 6753570808`, `teamId: KX5V8R5D9N` | Android builds auto-deploy via `.github/workflows/android_build.yml`; iOS uploads manually via Xcode |

## App Event Instrumentation vs. GA4 Key Events

Only two custom events are emitted via `FirebaseAnalyticsSink` inside `lib/core/analytics/analytics_service.dart` (never inside `Widget.build()`):
- **`parking_details`** (`borough`, `site_id`, `rack_type`): Logged once per rack tap inside `ParkingMapScreen._navigateToDetails` via `AnalyticsService.logParkingDetailsViewed` (`DEV-P0-2` fixed on `develop`, awaiting release). Do **not** mark as a GA4 Key Event until post-`1.2.0` release data confirms clean 1:1 tap counts.
- **`navigation`** (`borough`, `site_id`, `rack_type`): Logged once when the user taps Navigate in `ParkingSpotDetails._showMapSelection` via `AnalyticsService.logNavigationStarted`. Marked as custom GA4 Key Event (`properties/507306449/keyEvents/13260137438`).

GA4 (`properties/507306449`) defines **`6` Key Events** post-`MKT-P0-3` (`2026-12-16`): `5` non-deletable purchase/open defaults (`first_open`, `in_app_purchase`, `purchase`, `app_store_subscription_convert`, `app_store_subscription_renew`) and `1` valid custom event (`navigation`). All `7` unused template Key Events (`session_start`, `add_to_wishlist`, `add_to_cart`, `begin_checkout`, `view_item`, `view_item_list`, `view_search_results`) were deleted on `2026-12-16` to eliminate the `session_start` iOS `PURCHASE` leak alongside `P0.2`.

- **Planned MMP Layer (`P2.9` — [docs/specs/appsflyer-attribution.md](../../../docs/specs/appsflyer-attribution.md)):** When `AppsFlyerAnalyticsSink` (`appsflyer_sdk` v7) is integrated into `lib/core/analytics/analytics_service.dart`, maintain a **single iOS `SKAdNetwork` owner** — per the `2026-12-16` decision, plan to atomically transfer `SKAdNetwork` ownership from Firebase (`GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED = false` in `Info.plist`) to AppsFlyer when `P2.9` ships (or keep `disable_skadnetwork = true` if staying on Firebase SKAN), and never mark AppsFlyer conversions as `Primary` alongside Firebase `First open` in Google Ads `9831047929`.

## Standard Growth Audit Workflow

1. **Pull Funnel & Key Event Health (`google-analytics` MCP):** Run `run_report` on `properties/507306449` split by `platform` (`iOS` vs. `Android`) for `30daysAgo`–`yesterday` and `2025-10-02`–`yesterday` checking `activeUsers`, `newUsers`, `sessions`, `engagedSessions`, `dauPerMau`, `wauPerMau`, `first_open`, `parking_details`, `navigation`, `app_remove`, and `app_exception`. Cross-check `FirebaseAnalytics.instance.logEvent` in `lib/` against `list_key_events`.
2. **Pull Acquisition & Attribution Health (`google-ads` MCP):** Query `campaign`, `conversion_action`, `segments.conversion_action_name`, `segments.ad_network_type`, and `ad_group_ad_asset_view` on `customer_id: "9831047929"` (`WHERE campaign.name LIKE '%Bike%'`). Compare Google Ads `First open` conversions against GA4 `sessionGoogleAdsCampaignName` (`bikes - android aci`, `bikes - ios aci`).
3. **Pull Store Vitals, Reviews & Metadata (`play-console` & `app-store-connect` MCPs):** Check `list_tracks`, `search_error_issues`, `list_reviews`, `list_listings`, `get_app_metadata`, and `list_customer_reviews`; inspect `/Users/homac/bikespotnyc/promo_videos/` read-only for creative coverage (`16:9`, `1:1`, `9:16`).
4. **Update Records:** Write refreshed timestamped metrics to [references/baseline-snapshot.md](./references/baseline-snapshot.md) and update the **Baseline Metrics Snapshot** and rankings in [docs/roadmap.md](../../../docs/roadmap.md).
