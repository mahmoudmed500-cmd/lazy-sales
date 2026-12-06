# lazy backend

FastAPI service that turns a spoken sales sentence into structured rows in
Supabase.

```
POST /log-voice-sale   (multipart: logged_by, audio + header X-Shop-Pin)
GET  /health
```

Pipeline: audio → Gemini 3.5 Flash Lite (Structured Outputs) → one Supabase row per
item → response.

## 1. Local setup

```bash
cd backend
python -m venv .venv
# Windows
.\.venv\Scripts\activate
# macOS / Linux
source .venv/bin/activate

pip install -r requirements.txt
copy .env.example .env      # macOS/Linux: cp .env.example .env
```

Edit `.env` and fill in:

| Variable | Where to find it |
| --- | --- |
| `GEMINI_API_KEY` | https://aistudio.google.com/apikey |
| `SUPABASE_URL` | Supabase → Project Settings → API → Project URL |
| `SUPABASE_SERVICE_ROLE_KEY` | Supabase → Project Settings → API → `service_role` secret |
| `SHOP_PIN` | Any PIN you choose, e.g. `1234`. The app must send the same value. |

Run it:

```bash
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Check it:

```bash
curl http://localhost:8000/health
```

Manual test with a real recording:

```bash
curl -X POST http://localhost:8000/log-voice-sale ^
  -H "X-Shop-Pin: YOUR-SHOP-PIN" ^
  -F "logged_by=Mouhamed" ^
  -F "audio=@sale.m4a"
```

On macOS/Linux use `\` instead of `^` for line continuations.

The interactive API docs are at http://localhost:8000/docs.

## 2. Supabase schema

Open Supabase → **SQL Editor** → **New query**, paste the contents of
[`supabase_schema.sql`](supabase_schema.sql), and run it once.

What it does:

- creates `public.sales` and an index on `created_at`
- enables Realtime for the table (and `replica identity full` for edit/delete
  events)
- turns on Row Level Security: the app (anon key) can `select`, `update`,
  `delete`; **insert is backend-only** through the `service_role` key

Re-run safe: every statement is idempotent.

## 3. Deploy

### Railway

1. Create a new project → **Deploy from GitHub repo** (or `railway up` from this
   folder).
2. Railway detects the `Dockerfile` automatically.
3. Add the environment variables from `.env.example` in the **Variables** tab.
4. **Settings → Networking → Generate Domain**. Your backend URL is now
   `https://<name>.up.railway.app`.

### Render

1. **New → Web Service**, connect the repo, root directory `backend`.
2. Runtime **Docker** (uses `Dockerfile`), or Python with build
   `pip install -r requirements.txt` and start
   `uvicorn main:app --host 0.0.0.0 --port $PORT`.
3. Add the same environment variables.
4. Deploy; Render gives you `https://<name>.onrender.com`.

Notes:

- Use the **service_role** key only here. It must never ship inside the APK.
- `ALLOWED_ORIGINS=*` is fine for the mobile app (it sends no browser CORS
  preflight) and for quick testing. Restrict it if you add a web client.
- Free tiers sleep when idle; the first request after sleep can take ~30 s. The
  app's upload timeout is 120 s to cover this.

## 4. Response shape

```json
{
  "transcript": "Deux câbles iPhone 400 et réparé charging port 1500",
  "count": 2,
  "items": [
    {
      "id": "0f1c...",
      "item_name": "Câble iPhone",
      "quantity": 2,
      "price": 400,
      "logged_by": "Mouhamed",
      "raw_transcript": "Deux câbles iPhone 400 et réparé charging port 1500",
      "created_at": "2026-12-05T10:15:00.123456+00:00"
    },
    {
      "id": "6a2d...",
      "item_name": "Réparation port de charge",
      "quantity": 1,
      "price": 1500,
      "logged_by": "Mouhamed",
      "raw_transcript": "Deux câbles iPhone 400 et réparé charging port 1500",
      "created_at": "2026-12-05T10:15:00.123456+00:00"
    }
  ]
}
```

`price` is the **total line price** in MRU. If the speaker says a unit price
("400 chacun") the model multiplies it by the quantity.

### Error codes

| Code | Meaning |
| --- | --- |
| 401 | Missing or wrong `X-Shop-Pin` |
| 413 | Audio larger than `MAX_AUDIO_MB` |
| 415 | Unsupported audio type |
| 422 | Empty `logged_by`, empty audio, or unreadable request |
| 502 | Gemini failed or Supabase insert failed |
| 503 | Server missing Gemini/Supabase configuration |

## 5. Audio formats

Gemini accepts `.m4a`/`.mp4` (`audio/m4a`), `.aac`, `.mp3`, `.wav`, `.aiff`,
`.ogg`, `.flac`, `.opus` and `.webm`. The Flutter app records AAC-LC in an
`.m4a` container, so no transcoding is needed.

## 6. Hardening (optional)

The schema lets any holder of the APK edit or delete sales from the app, which
is what the shop asked for. If that is too open, move edits and deletes behind
PIN-checked backend endpoints:

1. `POST /sales/{id}/update` and `DELETE /sales/{id}` in `main.py`, guarded by
   `_check_pin`.
2. Drop the anon `update`/`delete` policies and revoke those grants.
3. Point `SalesRepository.updateSale` / `deleteSale` at the new endpoints.
