# Feature Spec: Secure & Covered Bicycle Parking Layer

- **Slug:** `secure-parking-layer`
- **Roadmap ID:** `DEV-P2-5` (`P2.6`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Draft — Research Complete & Backend Decision Needed`
- **Target Module(s):** `lib/core/models/secure_spot.dart`, `lib/core/data/secure_spots_repository.dart`, `lib/features/secure_parking/`, `lib/features/map/parking_map_screen.dart`, `assets/secure_spots.geojson`, *(new ETL script or external backend repo)*

---

## 1. Problem & Evidence
- **User Problem:** Fear of theft (especially for e-bikes, cargo bikes, and commuter bikes) and exposure to rain/snow are the #1 pain points voiced by NYC cyclists (`r/NYCbike`). Sidewalk racks cannot solve multi-hour or overnight theft anxiety.
- **Opportunity:** Google Maps does not distinguish enclosed modular bike pods, staffed indoor parking garages legally required to store bikes, or weather-covered DOT shelters. Offering a verified **Secure & Covered** overlay creates BikeSpotNYC's strongest organic differentiation moat.

---

## 2. Backend Audit Finding (Same Repo vs. Separate Repo)
We audited the full git history (`870a5fd..53163ae`), `firebase.json`, `scripts/`, and `.github/workflows/` of `sokoloff06/bikespotnyc`:
- **No backend code lives in this repository.**
  - `firebase.json` configures only FlutterFire client platforms (and now `remoteconfig`). There is no `functions/`, no `firestore.rules`, no Cloud Run service, and no scheduled data-sync workflow in this repo.
  - Historically, `lib/api_service.dart` (commit `870a5fd`) queried NYC Open Data directly (`592z-n7dk.json`), and commit `412a500` switched the app to read a pre-built **`/files/bike_spots.geojson`** file from Firebase Storage (`bikespot-nyc`). Whatever script or Cloud Function currently refreshes `/files/bike_spots.geojson` lives **outside** this repo (or is run manually).
- **What You Need to Decide Before Implementation:**
  - **Option A — Connect Your Existing Backend Repo:** If you already maintain a separate repo/Cloud Function that generates `/files/bike_spots.geojson`, extend that repo to emit `/files/secure_parking.geojson` to the same Firebase Storage bucket (`gs://bikespot-nyc.firebasestorage.app/files/secure_parking.geojson`).
  - **Option B — Self-Contained `$0/mo` Scheduled ETL in This Repo *(Recommended if no live backend repo exists)*:** Add `scripts/build_secure_parking_geojson.py` + a weekly GitHub Actions cron workflow (`.github/workflows/sync_secure_parking.yml`) that fetches public NYC Open Data feeds, merges the curated pods manifest, geocodes new garage records using cached coordinates, and uploads `/files/secure_parking.geojson` to Firebase Storage (zero always-on server cost, zero new Firebase Functions billing).
  - **Note on Live Transactional Backend:** You do **not** need Firestore / Cloud Functions / App Check for `P2.6` v1 (read-only overlay). A live transactional backend is only required later when adding **crowd-reported garage rejections, missing racks, or real-time status** (`P2.8` / `DEV-P2-7`).

---

## 3. NYC Secure & Covered Parking Data Availability Audit

| Source | Type / Security Tier | API / Open Data Status | Key Limitations & ETL Needs |
| :--- | :--- | :--- | :--- |
| **1. NYC DOT / JCDecaux `Bicycle Parking Shelters`** | `covered_shelter` (open-access weather-covered stainless racks for 8 bikes) | **Public NYC Open Data** (Socrata JSON/GeoJSON/KML; neighborhood counts also appear in NTA dataset `fg5j-q5nk` under `street_furniture_bike_shelters`). | Open/un-locked (rain protection, not theft-proof). Refresh directly via Socrata API during ETL. |
| **2. DCWP `Legally Operating Businesses` (Local Law 51 / Admin Code § 20-327.1)** | `staffed_garage` (indoor commercial garages legally mandated to allocate bike spaces for qualifying 50+/100+ auto-space garages) | **Public NYC Open Data Socrata API:** `https://data.cityofnewyork.us/resource/w7w3-xahh.json` (`business_category` = Garages / Parking Lots, `license_status` = Active). | **No indoor bike-space count, no pricing, no e-bike/UL-2849 policy, and no guarantee of lat/lng on every row.** ETL must filter active garages, geocode `address_building_` + `address_street_name` + `borough` + `address_zip` once (cached by `license_nbr`), and optionally cross-reference § 20-327.1 violation records to flag non-compliant garages. Always show a clear caveat disclaimer (`"Verify bike access, rate & e-bike policy before arrival"`). |
| **3. Oonee Modular Pods & Mini-Hubs** | `enclosed_pod` (keycard/app-locked steel pod; e-bike/weather protected) | **No public Open Data or open real-time API.** Managed via the proprietary Oonee mobile app. | Locations are low-churn and stable (e.g., Grand Central Mini, Port Authority, Atlantic Terminal / Barclays, Hudson Square, Domino Park, Meatpacking). Maintain a versioned `curated_secure_hubs.json` manifest with deep-link handoff (`booking_url`) to Oonee's app/web signup. |
| **4. NYC DOT 500-Location Secure Bike Parking Network (`Tranzito`, 2026 Rollout) & MTA Lockers** | `enclosed_pod` (citywide modular hubs, e-bike charging & cargo bike bays) | NYC DOT awarded the 5-year 500-location contract to **Tranzito** (`tranzito.org`) in late 2025; public feedback portal launched May 2026. No live public GBFS-style API announced yet. | Design the GeoJSON schema now so new Tranzito & MTA locker sites drop directly into `/files/secure_parking.geojson` over-the-air with zero app rebuilds. |

---

## 4. Normalized GeoJSON Schema (`/files/secure_parking.geojson` + bundled `assets/secure_spots.geojson`)
```json
{
  "type": "Feature",
  "geometry": { "type": "Point", "coordinates": [-73.9776, 40.6844] },
  "properties": {
    "secure_id": "oonee-atlantic-terminal",
    "name": "Oonee Pod — Atlantic Terminal",
    "operator": "Oonee",
    "security_tier": "enclosed_pod",
    "address": "139 Flatbush Ave, Brooklyn, NY 11217",
    "access_type": "app_membership",
    "price_summary": "Free / waitlist via Oonee",
    "hours": "24/7",
    "capacity": 20,
    "ebike_allowed": true,
    "charging_available": false,
    "booking_url": "https://www.oonee.us",
    "source": "curated",
    "last_verified": "2026-12-21"
  }
}
```
Allowed `security_tier` values:
- `'enclosed_pod'` — Locked app/keycard pods (Oonee, future Tranzito hubs, transit lockers).
- `'staffed_garage'` — DCWP-licensed commercial garages subject to Local Law 51 (§ 20-327.1).
- `'covered_shelter'` — NYC DOT / JCDecaux rain-covered street shelters.

---

## 5. Planned Mobile UX & Accessibility
- **Filter Integration:** Add a `Secure & Covered` pill (high-contrast violet `#6D28D9` on light / `#A78BFA` on dark) in `SpotFilterBar` backed by `SecureSpotsRepository` (mirroring `SpotsRepository`'s offline-first `.seed.tmp` + `.download.tmp` atomic Firebase Storage sync and `LocalGeoJsonServer` loopback on Android).
- **Distinct Map Symbology:** Render secure hubs as unclustered or softly clustered violet circles/shield icons with white halos so they are visually distinct from `#13795B` Bike Corrals and `#1E63B5` Sidewalk Racks (never relying on color alone — show tier badge label inside `SpotDetailsSheet`).
- **Details Sheet Additions:** Display security tier badge, operator, hours, capacity, e-bike/charging chips, clear Local Law 51 caveat on garages, **Open Provider App / Info** (`booking_url`) button, **Navigate**, **Street View**, and **Save**.
- **Accessibility:** `>=48x48` dp / `>=44x44` pt tap targets, `>=4.5:1` contrast, explicit screen-reader labels naming tier & operator.

---

## 6. Analytics & Conversion Events
| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event? |
| :--- | :--- | :--- | :--- |
| `secure_layer_toggled` | User activates/deactivates Secure & Covered filter | `enabled` (`true` \| `false`), `tier_filter` | No |
| `secure_hub_booking_opened` | User taps provider link (`booking_url`) | `secure_id`, `operator`, `security_tier` | No |

---

## 7. Next Steps & Verification Plan
1. Confirm backend repo decision: **Option A** (connect existing `/files/bike_spots.geojson` updater repo) vs. **Option B** (add weekly GitHub Actions ETL in this repo).
2. Verify exact live Socrata 4x4 dataset ID for NYC DOT `Bicycle Parking Shelters` and test `w7w3-xahh.json` garage count + geocoding coverage.
3. Implement `SecureSpot`, `SecureSpotsRepository`, `assets/secure_spots.geojson`, map layer, and unit/WCAG tests.
4. Optional Phase 2 (`P2.8`): Add Firestore + App Check (`firestore-rules-author`) for crowd-reported garage bike acceptance (`"Accepted my bike"` / `"Refused e-bike"`).
