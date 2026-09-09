# 🛵 Peleka Rider — Flutter App (Kigali)

The rider-side companion to the Peleka customer app and admin dashboard.
Monochrome design — black primary, white surfaces, grey ramp — with colour
reserved for delivery outcomes.

---

## ✨ What's built

### Dashboard
- **On/off duty toggle** — the single most important control. Going online
  starts GPS pings *and* tells the backend, so dispatch and the admin live map
  both see the rider.
- Today's earnings, current delivery, and a preview of new offers.

### Job offers
- Live **15-minute countdown** per offer, turning red under 5 minutes.
- Shows **rider earnings**, distance, weight and flags before deciding.
- Accept → routed straight into the working screen. Decline with a reason.
- Auto-refreshes every 20s; countdowns tick every second.

### Active job — where riders live while working
- **Real road route** drawn from OSRM, with distance + ETA along the road
- **Live rider marker** — a navigation arrow that rotates with heading
- **Navigate** hands off to Google Maps / Waze via a `geo:` intent
- **Call sender / recipient** as large tap targets, falling back to copying
  the number if there's no dialer
- **Progress rail** across all six states
- **One clear next action** pinned to the bottom
- **Camera proof capture** — uploads the photo *first*, then changes status,
  because the backend rejects `picked_up` without a `pickup_photo`

### Earnings + history
Daily / weekly / monthly toggle, bar chart trend, and a history tab of
completed jobs with per-job payouts.

### Profile & notifications
Stats, vehicle details, edit profile, change password, sign out (goes offline
and stops GPS first). Notification inbox taps through to the related job.

---

## 🗺️ Navigation: what this app does and doesn't do

**In-app map** shows the road route, both pins, and the rider's live position.
It answers *"where am I relative to the drop, and what shape is this trip"*.

**Turn-by-turn is handed off** to Google Maps or Waze. This is deliberate, and
it's how Uber, Bolt and Glovo work — riders keep their maps app in a phone
mount, and rebuilding voice guidance, re-routing and traffic inside the app
isn't worth it.

```dart
// geo: lets the rider use whichever maps app they trust
final geo = Uri.parse('geo:$lat,$lng?q=$lat,$lng($label)');
```

### The route line

`lib/core/api/route_service.dart` fetches real driving geometry from OSRM — the
same OpenStreetMap data the tiles come from — so the line follows roads the
rider can actually see. It's cached per leg, and if routing is unavailable the
map falls back to a **dashed straight line**, so a rider in a dead zone can
still see roughly where they're going and can tell it isn't a real route.

> ⚠️ **Defaults to OSRM's public demo server**, which is fair-use only. Fine
> for testing; before running a fleet, either self-host with the Rwanda extract
> or add a cached `/api/routes` endpoint to the backend reusing the OSRM logic
> already in `src/lib/distance.js`. Point the app at it with:
> `--dart-define=OSRM_URL=https://your-routing-host`

---

## 📡 GPS pings — one subscription, two streams

`lib/core/api/location_service.dart` runs **one** GPS subscription feeding:

| Endpoint | Purpose | When |
| -------- | ------- | ---- |
| `POST /api/rider/location` | heartbeat → admin live map | while online |
| `POST /api/shipments/:id/track` | live trail → customer's tracking screen | while a job is active |

Throttled to one ping per 10s with a 15m distance filter, so a stationary rider
doesn't drain battery or hammer the database. A failed ping never kills the
stream — riders lose signal constantly.

The map marker reads the GPS stream *directly* rather than going through this
service, so it stays smooth without changing ping frequency.

> **Cost note:** at 100 riders this is roughly 864k writes/day. If Neon usage
> climbs, the first lever is pinging only while a job is active.

---

## ▶️ Run

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=https://peleka-server.vercel.app
```

APK:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://peleka-server.vercel.app
```

> The backend URL is compiled in. Use the **Vercel URL** — it's stable, unlike ngrok.

---

## 🔑 Rider accounts

Riders can't self-register. Create them in the admin dashboard
(**Riders → New rider**), then **approve** them. The login screen rejects
non-rider roles with a clear message.

---

## 🧪 End-to-end test

1. **Customer app**: book a delivery → pay with Paypack → `awaiting_assignment`
2. **Admin dashboard**: Shipments → open it → **Assign rider**
3. **Rider app**: go **online** → offer appears with countdown → **Accept**
4. Map shows the road route and your live position
5. Tap **Navigate** → your maps app opens
6. **"I'm on my way"** → **"Confirm pickup"** (camera required)
7. **"Start transit"** → **"Out for delivery"** → **"Confirm delivery"** (camera)
8. **Customer app**: watch the rider marker move throughout
9. **Rider app**: Earnings → the completed job and payout appear

---

## 🧱 Every fix from this build, baked in

- Router built **once** (no `ref.watch`) — no infinite splash spinner
- Root path `/` resolves — no `GoException: no routes for location: /`
- **Auth-guarded providers** — no "401 Missing Bearer token" storm after signout
- Signout navigates *before* clearing state — no black screen
- `encryptedSharedPreferences: false` — no secure-storage migration hang
- Bootstrap timeout — a stalled storage read can't strand the splash
- Modal builders named `ctx`, not `_` — Dart 3.7+ wildcard compliance
- Material Icons only — no `lucide` / const-expression errors
- Photo clamped to 4 MB — can't breach Vercel's request-body limit
- **AGP 8.11.1 · Kotlin 2.2.20 · Gradle 8.14.3 · Flutter ≥3.41** — current stable
- Friendly errors only — `AppException` never leaks Dio text to the UI
- Skeleton loaders instead of spinners and raw server errors

---

## ⚠️ Known gaps

- **Push notifications aren't wired.** Offers only appear when the app is open
  or refreshed. FCM needs the HTTP v1 API (the legacy `FCM_SERVER_KEY` was
  removed by Google in June 2024) using a service account.
- **Background GPS is foreground-biased.** Android may throttle pings when the
  screen is off for long periods; a foreground service notification would make
  it reliable.
- **No offline queue.** Status changes need connectivity.
- **Proof photos need Vercel Blob configured.** If `BLOB_READ_WRITE_TOKEN`
  isn't set on the deployment, capture works but upload fails.

---

## 🧾 License
Copyright © Peleka. All rights reserved.
