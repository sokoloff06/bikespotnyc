# Feature Spec: Saved Parking Spots (Local-First Bookmarks)

- **Slug:** `saved-spots`
- **Roadmap ID:** `DEV-P2-4` (`P2.4`)
- **Owner / Strategist:** `product-strategist`
- **Status:** `Implemented on develop (Wave 3 — Phase 1)` *(merged in `b735c31`; awaiting `v1.4.0` release)*
- **Target Module(s):** `lib/features/saved_spots/`, `lib/core/models/parking_spot.dart`, `lib/features/spot_details/widgets/spot_details_sheet.dart`, `lib/features/map/parking_map_screen.dart`

---

## 1. Problem & Evidence
- **User Problem:** Repeat commuters lock up at the same favorite racks/corrals near work, home, or regular stops, and want 1-tap recall and visual recognition on the map without re-searching or tapping around clusters.
- **Evidence:** Low repeat stickiness (`DAU/MAU 1.68%`, `WAU/MAU 8.37%`). Bookmarking spots works 100% offline with zero backend cost and lays the foundation for future *"Where I Locked Up"* pin photo/timer extensions.

---

## 2. User Experience & Acceptance Criteria
- **Bookmark Toggle:** `SpotDetailsSheet` displays a bookmark icon button (`>=44x44` pt iOS / `>=48x48` dp Android) beside **Navigate**, preserving the street title's horizontal width at `320x480 @ 2.0x`. Toggling persists immediately in `SharedPreferences` (`saved_parking_spots_v1`) with serialized write queuing.
- **Map Highlight Ring:** Saved racks display an unclustered warm-amber halo ring (`#D97706`, transparent center, `radius: 13.5`) above `spots-singles` so saved spots stand out immediately.
- **Saved Spots Sheet (`SavedSpotsSheet`):** Accessible from `SavedSpotsPillButton` beside the search bar (displaying count badge when `> 0`). Lists most-recently-saved spots with live distance from user GPS (when available), 1-tap **View on Map** (`flyTo zoom: 17.5` + opens `SpotDetailsSheet`), 1-tap **Navigate**, and 1-tap **Remove**.
- **Empty State:** Friendly onboarding text explaining how to tap the bookmark icon on any bike rack card.
- **Accessibility:** Explicit `Semantics(toggled: isSaved, label: ...)` on the bookmark button, `SemanticsRole.dialog` + `scopesRoute` + `namesRoute` on `SavedSpotsSheet`, `>=4.5:1` amber contrast (`#B45309` light / `#FBBF24` dark), and `2.0x` text-scale scrollability.

---

## 3. Architecture & File Boundaries
- **Create:**
  - `lib/features/saved_spots/saved_spots_repository.dart`
  - `lib/features/saved_spots/widgets/saved_spots_sheet.dart`
  - `test/features/saved_spots/saved_spots_test.dart`
- **Modify:**
  - `lib/core/models/parking_spot.dart` (`toJson()`)
  - `lib/core/analytics/analytics_service.dart` (`logSpotSavedToggled`)
  - `lib/features/spot_details/widgets/spot_details_sheet.dart` (optional `isSaved` / `onToggleSaved`)
  - `lib/features/map/parking_map_screen.dart` (`saved-spots` highlight layer, pill button, sheet launch)

---

## 4. Analytics & Conversion Events
| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event? |
| :--- | :--- | :--- | :--- |
| `spot_saved_toggled` | Once per bookmark save or remove tap | `borough`, `site_id`, `rack_type`, `action` (`saved` \| `removed`), `saved_count` | No |

---

## 5. Verification Plan
- [x] `SavedSpotsRepository` unit tests cover offline JSON round-trip, ordering (newest first), deduplication, and serialized concurrent toggles.
- [x] `SavedSpotsSheet` widget & WCAG tests pass in light/dark mode on Android & iOS at `2.0x` text scaling.
- [x] `flutter_a11y_agent` review passes.
