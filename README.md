# lazy — Mauritania phone shop voice sales

Hold one button, speak the sale, and the app writes it down. The shop worker can
mix English, French, Arabic and Hassaniya in a single sentence; Gemini pulls out
the items, quantities and MRU prices, saves them to Supabase, and every phone in
the shop sees the new sale appear live.

```
┌─────────────────┐   audio + PIN   ┌──────────────────┐   items   ┌────────────┐
│  Flutter APK    │ ──────────────► │  FastAPI backend │ ────────► │  Supabase  │
│  (record/hold)  │                 │  Gemini 3.5 Lite │           │  `sales`   │
└─────────────────┘                 └──────────────────┘           └─────┬──────┘
        ▲                                                               │
        └──────────────── Realtime (INSERT/UPDATE/DELETE) ──────────────┘
```

- `app/` — Flutter Android app (Dart, dark one-hand UI).
- `backend/` — FastAPI + Gemini + Supabase service. See
  [`backend/README.md`](backend/README.md) for its own docs.
- `backend/supabase_schema.sql` — the table, RLS policies and Realtime setup.

## What the worker gets

- **First launch:** name, backend URL, shop PIN. Editable later via the gear icon.
- **Dashboard:** today's revenue, items sold, sales logged, and a live feed,
  newest first, shared across all phones.
- **Giant hold-to-speak button:** pulse + timer while recording, spinner while
  uploading. Release to save. Snackbar confirms what was saved, or offers
  **RETRY** without re-recording.
- **Tap a sale** to fix the item name, quantity or total, or delete it.
- **Info icon** on a sale shows the raw transcript Gemini heard.

## 1. Prerequisites

| Tool | Version used here | Notes |
| --- | --- | --- |
| Flutter | 3.44.6 (Dart 3.12.2) | `flutter doctor` must pass for Android |
| Android SDK | API 36 | installed by Android Studio |
| Python | 3.12 | for the backend |
| Supabase | free project | Postgres + Realtime |
| Gemini API key | AI Studio | free tier is enough for a small shop |

## 2. Create the Supabase table

Supabase Dashboard → **SQL Editor** → **New query** → paste
[`backend/supabase_schema.sql`](backend/supabase_schema.sql) → **Run**.

Then collect from **Project Settings → API**:

- **Project URL** → `SUPABASE_URL`
- **anon / publishable key** → `SUPABASE_ANON_KEY` (safe to ship in the APK)
- **service_role secret** → backend only, never in the app

## 3. Run the backend

```bash
cd backend
python -m venv .venv
.\.venv\Scripts\activate            # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt
copy .env.example .env              # macOS/Linux: cp .env.example .env
```

Fill `backend/.env`:

```env
GEMINI_API_KEY=...
GEMINI_MODEL=gemini-3.5-flash-lite
SUPABASE_URL=https://YOUR-PROJECT.supabase.co
SUPABASE_SERVICE_ROLE_KEY=...
SHOP_PIN=YOUR-SHOP-PIN
```

Start it:

```bash
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Verify: open http://localhost:8000/health — you should see `"status": "ok"`.

For a phone on the same Wi-Fi, use your PC's LAN IP as the backend URL, e.g.
`http://192.168.1.20:8000`, and allow port 8000 through the firewall. On the
Android emulator use `http://10.0.2.2:8000`.

### Quick public URL from this PC (no account)

If you just want the phone to reach the backend now, run the included script:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File backend\start-tunnel.ps1
```

It starts the backend and a free Cloudflare quick tunnel, then prints a
`https://<random>.trycloudflare.com` URL. On this machine there is a
**lazy server** desktop shortcut that does the same. The URL changes each
time the tunnel restarts (re-enter it in the app), and the PC must stay on.

### Deploy to Render or Railway

The included `Dockerfile` is ready for both. Render needs a Git repository;
Railway can deploy this folder directly with its CLI.

**Render (free tier available):**

1. Push the project to GitHub.
2. Render → **New → Web Service** → connect the repository.
3. Set **Root Directory** to `backend` and **Runtime** to **Docker**.
4. Add these environment variables:
   `GEMINI_API_KEY`, `GEMINI_MODEL=gemini-3.5-flash-lite`,
   `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SHOP_PIN=YOUR-SHOP-PIN`,
   `ALLOWED_ORIGINS=*`, `MAX_AUDIO_MB=10`.
5. Deploy, then open `https://<service>.onrender.com/health`.
6. In the app's setup screen, enter that URL as the **Backend URL**.

**Railway:**

```bash
npm install -g @railway/cli
cd backend
railway login
railway init
railway up
```

Then add the same variables in **Variables** and click
**Settings → Networking → Generate Domain**.

After deploying, you do **not** need to rebuild the APK: the backend URL is
entered in the app. See [`backend/README.md`](backend/README.md#3-deploy) for
more detail.

Bootstrap the Git repository once, then push to GitHub:

```bash
git add .gitignore README.md app backend
git commit -m "Build lazy voice sales app"
git branch -M main
git remote add origin https://github.com/YOUR-NAME/lazy-sales.git
git push -u origin main
```

## 4. Run the app in debug

From the repo root:

```bash
cd app
flutter pub get
flutter run ^
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co ^
  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY
```

On macOS/Linux replace `^` with `\`. On the first launch enter:

- **Your name** — shown on every sale you log
- **Backend URL** — e.g. `https://voice-sales.up.railway.app`
- **Shop PIN** — must equal `SHOP_PIN` on the backend

Tap **Test server** to confirm the URL before saving.

### Run on the PC (Windows desktop)

`app/windows` is included, so you can test the full flow — including the real
microphone and upload — without a phone:

```bash
cd app
flutter run -d windows ^
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co ^
  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY
```

`app/web` is included too (`flutter run -d chrome`), but web builds cannot open
a temporary audio file, so use Windows or the phone to test voice uploads.

### Android permissions

Already set in
[`app/android/app/src/main/AndroidManifest.xml`](app/android/app/src/main/AndroidManifest.xml):

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />
```

`INTERNET` is what lets the app talk to your backend and Supabase Realtime.
`usesCleartextTraffic="true"` is set so `http://192.168.x.x:8000` works for local
testing; production URLs should be `https://`.

## 5. Build the release APK

```bash
cd app
flutter build apk --release ^
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co ^
  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY
```

The APK lands at:

```
app/build/app/outputs/flutter-apk/app-release.apk
```

Send that file over WhatsApp / Bluetooth / USB and install it
(**Allow install from unknown sources**). The generated Gradle config signs
release builds with the debug key, which is fine for sideloading. For the Play
Store, create a keystore and a `key.properties` + signing config in
`app/android/app/build.gradle.kts`.

To build one APK that installs on both older and newer phones:

```bash
flutter build apk --split-per-abi --release ...
# or a single fat APK (default):
flutter build apk --release ...
```

### Changing servers later

The Supabase URL and anon key are compiled into the APK. To point the app at a
different Supabase project, rebuild with new `--dart-define` values. The backend
URL and PIN can be changed on the phone from the gear icon.

## 6. Voice examples

| Spoken | Saved rows (`price` = line total, MRU) |
| --- | --- |
| "Deux câbles iPhone 400 et réparé charging port 1500" | Câble iPhone ×2 — 400; Réparation port de charge ×1 — 1500 |
| "Chargeur Type-C mille cinq cents, une batterie iPhone 11 deux mille" | Chargeur Type-C ×1 — 1500; Batterie iPhone 11 ×1 — 2000 |
| "Battery for Samsung A14, 2500, and screen protector 300" | Batterie Samsung A14 ×1 — 2500; Protection d'écran ×1 — 300 |

A missing price becomes `0` instead of a guess. Greetings and chit-chat are
ignored. A clip with no sale returns an empty list and the app says so.

## 7. Tests and checks

```bash
# Flutter static analysis + unit tests
cd app
flutter analyze
flutter test

# Backend import/syntax check
cd ../backend
.\.venv\Scripts\python.exe -m py_compile main.py
```

## 8. Troubleshooting

| Symptom | Fix |
| --- | --- |
| App shows **Supabase is not configured** | Rebuild with both `--dart-define` flags. Check for typos in the key. |
| **Shop PIN rejected** | The PIN in Settings must equal `SHOP_PIN` on the backend. |
| **No connection to the server** | Wrong backend URL, or the phone cannot reach it. `curl <url>/health` from a phone browser. |
| First sale after idle fails | Free hosting sleeps. Wait ~30 s and tap **RETRY** on the snackbar. |
| Live feed stays **OFFLINE** | Realtime not enabled for `sales` — re-run `supabase_schema.sql`. |
| **Could not understand the audio** | Speak a bit closer/slower; keep clips under 60 s. |
| **Sale was understood but could not be saved** | The backend's `SUPABASE_SERVICE_ROLE_KEY` is wrong or is the anon key. Use the `service_role` secret. |
| Mic never opens | Android Settings → Apps → lazy → Permissions → Microphone. |
| Gradle dies: **insufficient memory / daemon disappeared** | Lower `org.gradle.jvmargs` in `app/android/gradle.properties` (this repo ships `-Xmx3G` for 8 GB machines). Close other apps and rebuild. |

## 9. Security notes

- The APK holds the Supabase **anon** key and the shop PIN. Anyone with the APK
  can read sales, and — by design, so the shop can fix mistakes — edit or delete
  them. Inserting sales is backend-only (service role).
- To lock edits/deletes behind the PIN too, route them through the backend; the
  steps are in [`backend/README.md`](backend/README.md#6-hardening-optional).
- Never commit `.env` or the service_role key. The root `.gitignore` already
  excludes them.
