# BikeSpotNYC Product & Growth Roadmap

## North Star & Core Funnel
**Goal:** Help NYC cyclists reliably find nearby bicycle parking and navigate to a rack with minimal friction, driving repeat organic usage and efficient paid acquisition.

**Core Funnel:**
`App Install` → `Map Loaded (spots rendered)` → `parking_details` (rack tapped) → `navigation` (turn-by-turn directions launched) → `Repeat Weekly Ride`

---

## Baseline Metrics Snapshot
*(To be populated and refreshed by `growth-analyst` / `product-strategist` using GA4, Google Ads, Google Play Console, App Store Connect, and Firebase Crashlytics MCPs.)*

| Channel / Metric | Identifier / Scope | Baseline Value | Last Updated | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **GA4 Property** | `TBD` | Active users / retention: `TBD` | `TBD` | Funnel conversion (`parking_details` → `navigation`) |
| **GA4 Key Events** | `navigation`, `parking_details` | `TBD` | `TBD` | Note: `parking_details` fires in `build()` in `v1.1.4+13` |
| **Google Ads** | Customer ID: `TBD` | Spend / CPI / CPA: `TBD` | `TBD` | Linked to GA4? `TBD` |
| **Google Play** | `com.visokolov.bikespotnyc` | Track / Rating / Crash-free: `TBD` | `TBD` | Top review themes: `TBD` |
| **App Store** | `com.visokolov.bikespotnyc` | Version / Rating / Downloads: `TBD` | `TBD` | Top review themes: `TBD` |

---

## Now (Engineering & Growth Foundation)
1. **Multi-Agent Gitflow, Docs & Growth Ops Setup** — `in progress`
   - Establish `develop`/`master` Gitflow, `AGENTS.md`, `docs/specs/_template.md`, specialist agents (`product-strategist`, `growth-analyst`), and `bikespot-growth` / `bikespot-ads-ops` skills.
2. **Modularize `lib/` & Centralize Analytics (`AnalyticsService`)** — `planned`
   - Split flat `lib/` into `lib/core/` and `lib/features/` so parallel feature worktrees do not collide on `lib/parking_map_screen.dart`.
   - Fix `parking_details` firing inside `ParkingSpotDetails.build()`, standardize event parameters (`rack_type`, `borough`, `site_id`), and remove redundant `lib/blueprint.md`.
3. **Instant Offline-First Cold Start (`assets/spots.geojson` Fallback)** — `planned`
   - Load bundled `assets/spots.geojson` immediately on first launch or offline startup while syncing `/files/bike_spots.geojson` from `firebase_storage` asynchronously.

---

## Next (Candidate Features — Prioritize via Analytics & Store Reviews)
- **Destination / Address Search:** Let riders search an NYC destination address or neighborhood before leaving home to preview nearby racks.
- **Rack Type & Capacity Filtering:** Filter map markers by `RackType` (e.g., Bike Corrals, Large Hoop, U-Rack) directly on the map.
- **Saved / Favorite Spots:** One-tap bookmarking for frequent commuter or errand destinations.
- **Spot Feedback / Missing Rack Report:** Allow users to report removed/damaged racks or suggest unmapped parking spots.

---

## Later
- Optional NYC bike lane / Citi Bike overlay toggles.
- Street-level context or proximity preview on spot details.

---

## Active Specs Tracker
| Spec | Status | Branch / Worktree | Notes |
| :--- | :--- | :--- | :--- |
| `_template.md` | Template Ready | — | Copy to `docs/specs/<feature-slug>.md` before implementation |
