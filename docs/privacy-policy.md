# BikeSpot NYC Privacy Policy

**Effective Date:** December 25, 2026  
**Live URL:** https://bikespot.visokolov.com/privacy  
**App ID:** `com.visokolov.bikespotnyc` (iOS & Android)

BikeSpot NYC ("NYC Bicycle Parking") is built and maintained by an independent developer to help New York City cyclists find public bicycle parking racks, Bike Corrals, sheltered pods, and garages. **No account, email address, phone number, or sign-in is required to use the app.**

## 1. Anonymous User Identifiers
When you optionally submit a community rack status report (*Still there*, *Damaged / Loose*, *Missing*, or *Blocked*), upload a rack photo, or flag a photo, the app creates a random, device-scoped anonymous identifier using **Firebase Anonymous Authentication**. It is used solely to prevent duplicate votes on the same rack and scope photo ownership/deletion, and is never linked to your name, email, or personal identity.

## 2. Optional Community Rack Photos & Moderation
Optional JPEG rack photos (max 2 MB) are stored in Firebase Cloud Storage and displayed publicly on that rack's details card. Please avoid including faces, license plates, or personal information. Tapping **Report photo** immediately hides and deletes flagged photos from Cloud Storage.

## 3. Advertising Measurement & iOS App Tracking Transparency (ATT)
We use **Google Firebase Analytics** and **Google Ads** conversion measurement to understand which cycling ads help NYC riders discover BikeSpot NYC while keeping the app free.
- **iOS:** Only if you tap *Allow* on Apple's App Tracking Transparency (ATT) prompt may your IDFA be accessed alongside product interactions (e.g., launching directions or first open) to measure ad effectiveness. Declining ATT keeps 100% of app functionality working.
- **Android:** Device advertising ID (`AD_ID`) and basic app events respect your Android OS privacy settings.

## 4. Location Data & Search
- **On-device GPS:** Used while the app is open to center the map and compute distances. Location history is not stored on our servers.
- **Destination Search:** Search queries are sent to the **Mapbox Geocoding API**. Clipboard *Paste* parsing runs locally on-device.
- **Map Tiles:** Rendered via the Mapbox Maps SDK under Mapbox's privacy policy.

## 5. Diagnostics, Stability & Abuse Prevention
Anonymized crash logs, performance metrics, and app attestation signals are processed via **Firebase Crashlytics**, **Firebase Performance Monitoring**, and **Firebase App Check**.

## 6. Saved Spots & External Services
Bookmarked racks (**Saved Spots**) and recent searches stay strictly local on your device. External handoffs (Apple/Google Maps, Street View, secure-parking provider links, NYC 311 web/SMS `311-692`/phone `311`) are governed by those services' respective privacy policies.

## 7. Data Deletion & Contact
- **Saved spots & preferences:** Delete inside the app or uninstall BikeSpot NYC.
- **Community rack photos:** Use **Report photo** inside any rack card for immediate removal, or open a request at https://github.com/sokoloff06/bikespotnyc/issues.
- **Tracking permissions:** Manage anytime in iOS *Settings → Privacy & Security → Tracking* or Android *Settings → Google → Ads*.
