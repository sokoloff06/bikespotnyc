# Feature Spec: Secure & Covered Bicycle Parking Layer

- **Slug:** `secure-parking-layer`
- **Roadmap ID:** `DEV-P2-5` (`P2.6`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Live in production backend + on develop mobile (v1.4.0+21)`
- **Target Module(s):** `sokoloff06/bikespotnyc-cloud` *(scheduled GeoJSON ETL -> Firebase Storage `/files/secure_parking.geojson`)* + `sokoloff06/bikespotnyc` (`lib/core/models/secure_spot.dart`, `lib/core/data/secure_spots_repository.dart`, `lib/features/secure_parking/`, `lib/features/map/parking_map_screen.dart`, `assets/secure_spots.geojson`)

---

## 1. Problem & Evidence
- **User Problem:** Fear of theft (especially for e-bikes, cargo bikes, and commuter bikes) and exposure to rain/snow are the #1 pain points voiced by NYC cyclists (`r/NYCbike`). Sidewalk racks cannot solve multi-hour or overnight theft anxiety.
- **Opportunity:** Google Maps does not distinguish enclosed modular bike pods, staffed indoor parking garages legally required to store bikes, or weather-covered DOT shelters. Offering a verified **Secure & Covered** overlay creates BikeSpotNYC's strongest organic differentiation moat.

---

## 2. Backend Repository Architecture (`sokoloff06/bikespotnyc-cloud`)
- **Confirmed Backend Repository:** **`https://github.com/sokoloff06/bikespotnyc-cloud`** (`git@github.com:sokoloff06/bikespotnyc-cloud.git`), separate from the mobile client repo (`sokoloff06/bikespotnyc`).
- **Recommended Multi-Repo Workspace Setup on This Mac:**
  - Clone as a **sibling primary checkout** at `/Users/homac/bikespotnyc-cloud` and add `/Users/homac/bikespotnyc-cloud` as a **second workspace folder** in the same Antigravity window (multi-root workspace).
  - **Do NOT symlink `bikespotnyc-cloud` inside `/Users/homac/bikespotnyc`:** symlinks inside the Flutter root pollute `dart analyze` / `flutter test` / `dependency_validator`, risk accidental git staging, and still resolve outside the workspace sandbox unless `/Users/homac/bikespotnyc-cloud` is itself an active workspace root.
  - Follow the same Gitflow isolation (`git -C /Users/homac/bikespotnyc-cloud worktree add -b feature/<slug> /tmp/bikespotnyc-cloud-wt-<slug> origin/develop`) when authoring backend ETL changes.
- **Integration Pattern (Mirrors `/files/bike_spots.geojson`):**
  - Extend `bikespotnyc-cloud` to ingest the 4 NYC secure/covered sources below, geocode & cache DCWP garage addresses by `license_nbr`, validate schema, and upload **`/files/secure_parking.geojson`** to Firebase Storage (`bikespot-nyc`).
  - Ship an initial snapshot as bundled `assets/secure_spots.geojson` in `bikespotnyc` so cold/offline launches work with zero network dependency while `SecureSpotsRepository` syncs `/files/secure_parking.geojson` atomically in the background.
  - **Note on Live Transactional Backend:** You do **not** need Firestore / App Check for `P2.6` v1 (read-only GeoJSON overlay). A transactional write backend is only needed later for **crowd-reported garage rejections, missing racks, or live status** (`P2.8` / `DEV-P2-7`).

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
1. ~~Confirm backend repo decision~~ — **Done:** `sokoloff06/bikespotnyc-cloud` is cloned at `/Users/homac/bikespotnyc-cloud`, aligned on `develop`/`main`, `storage.rules` synced with production, and documented in `bikespotnyc-cloud/AGENTS.md`.
2. ~~Verify exact live Socrata dataset IDs & implement ETL + rules~~ — **Done on `bikespotnyc-cloud` `develop` (pending live deploy approval):**
   - **NYC DOT / JCDecaux Bicycle Parking Shelters:** `dimy-qyej.geojson` (`17` shelters, `8` bikes each).
   - **DCWP Active Garages (Local Law 51 / § 20-327.1):** `w7w3-xahh.json` (`business_category='Garage & Parking Lot'`, `license_status='Active'`, `Bicycle Capacity > 0` = `1,407` garages; NYC Planning Labs GeoSearch fallback cached privately at `internal/secure_parking_geocode_cache.json`).
   - **Curated Enclosed Pods:** `functions/curated_secure_hubs.json` (`9` Oonee pods & Minis).
   - `functions/secure_parking_etl.py` + `fetch_secure_parking_daily` (`every day 09:30`, `512` MB) + `storage.rules` read-only `/files/secure_parking.geojson` validated via `firebase_validate_security_rules` (`OK: No errors detected.`) and `7/7` Python unit tests passing.
3. ~~Implement mobile layer, bundled snapshot & tests~~ — **Done on `bikespotnyc` `develop`:** `assets/secure_spots.geojson` (`1,433` features / `877,253` bytes), `SecureSpot`, `SecureSpotsRepository` (atomic `.seed.tmp` / `.download.tmp` / `.filter.tmp` + `_inFlightSeed` dedupe + `findById`), `SpotFilter.secureOnly`, `SecureTierFilterBar`, violet Mapbox layers & tap interactions, `SecureSpotDetailsSheet`, `SecureBookingLauncher`, and `secure_layer_toggled` / `secure_hub_booking_opened` analytics (`dart analyze` clean, `127/127` Flutter tests passing).
4. ~~Promote `bikespotnyc-cloud` `develop -> main` & deploy live~~ — **Done:** `storage.rules` and `fetch_secure_parking_daily` deployed live to `bikespot-nyc` (`2026-12-25`); both Cloud Scheduler jobs ran cleanly and `/files/bike_spots.geojson`, `/files/bike_spots.json`, and `/files/secure_parking.geojson` return `HTTP 200` (`internal/secure_parking_geocode_cache.json` returns `403`).
5. **v1.4.0+21 UX Refinement (`develop`):** Split `Garages` (copper `#9A3412`) out from `Sheltered` (violet `#6D28D9`, with `All Sheltered` / `Pods` / `Shelters` subcategories), overlay `Sheltered` on `All`, align cluster color ramps per category, add `mapFilterLoadingPill` + `onSourceDataLoadedListener` loading tracking, and switch Android `MainActivity` to `singleTask`.
5. Optional Phase 2 (`P2.8`): Add Firestore + App Check (`firestore-rules-author`) for crowd-reported garage bike acceptance (`"Accepted my bike"` / `"Refused e-bike"`).
