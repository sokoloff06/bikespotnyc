# Feature Spec: <Feature Title>

- **Slug:** `<feature-slug>`
- **Owner / Strategist:** `product-strategist`
- **Status:** `Draft` | `Ready for Dev` | `In Progress` | `Done`
- **Target Module(s):** `lib/features/<feature-slug>/`, `lib/core/...`

---

## 1. Problem & Evidence
- **User Problem:** Describe what cyclist pain point or growth bottleneck this addresses.
- **Evidence:** Cite specific metrics or quotes from GA4 funnels, Google Ads campaigns, Play Console / App Store reviews, or Firebase Crashlytics.

---

## 2. User Experience & Acceptance Criteria
- **Happy Path:** Step-by-step user interaction flow.
- **Platform Behavior:**
  - **iOS (`Cupertino`):** Specify sheet/dialog/control style.
  - **Android (`Material`):** Specify Material 3 widget/behavior.
- **Edge Cases & Offline Behavior:** Empty states, permission denials, offline cache fallback, error handling.
- **Accessibility Requirements (for `flutter_a11y_agent` review):**
  - Tap targets (`>=48x48` dp on Android, `>=44x44` pt on iOS).
  - `Semantics` labels/hints, contrast ratios, and dynamic text scaling support.

---

## 3. Architecture & File Boundaries
List the **exact files and directories** this feature may create or modify so parallel feature worktrees do not conflict:
- **Create:**
  - `lib/features/<feature-slug>/...`
  - `test/features/<feature-slug>/...`
- **Modify:**
  - `...`
- **Do Not Touch (Conflict Guard):**
  - List shared files reserved for other active branches, if any.

---

## 4. Analytics & Conversion Events
List every `firebase_analytics` event added or updated by this feature:

| Event Name | Trigger Moment | Parameters | Mark as GA4 Key Event / Ads Conversion? |
| :--- | :--- | :--- | :--- |
| `<event_name>` | Exact lifecycle/tap moment (never inside `build()`) | `param_a`, `param_b` | Yes / No |

---

## 5. Verification Plan
- [ ] `flutter analyze` passes with zero errors/warnings.
- [ ] Unit and widget tests pass (`flutter test`), including accessibility guideline checks (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`).
- [ ] Verified in `flutter_a11y_agent` review.
- [ ] Manual verification checklist (iOS & Android behavior, offline state, GA4 DebugView if applicable).
