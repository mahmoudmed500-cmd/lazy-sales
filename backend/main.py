"""Voice-activated sales logging API for a phone repair shop.

The service receives a short audio clip, asks Gemini Flash to transcribe it
and pull out the sold items, then writes one row per item to Supabase.
"""

from __future__ import annotations

import json
import logging
import os
import secrets
import time
from datetime import datetime, timezone
from functools import lru_cache
from pathlib import Path
from typing import Any

from dotenv import load_dotenv
from fastapi import FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from google import genai
from google.genai import types
from pydantic import BaseModel, Field, ValidationError
from starlette.concurrency import run_in_threadpool
from supabase import Client, create_client

load_dotenv()

logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s %(levelname)s %(name)s %(message)s",
)
logger = logging.getLogger("voice-sales")

GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite").strip()
SHOP_PIN = os.getenv("SHOP_PIN", "").strip()
MAX_AUDIO_BYTES = int(os.getenv("MAX_AUDIO_MB", "10")) * 1024 * 1024
ALLOWED_ORIGINS = [
    origin.strip()
    for origin in os.getenv("ALLOWED_ORIGINS", "*").split(",")
    if origin.strip()
]

# Gemini supported audio MIME types (https://ai.google.dev/gemini-api/docs/audio).
AUDIO_MIME_TYPES = {
    ".m4a": "audio/m4a",
    ".mp4": "audio/m4a",
    ".aac": "audio/aac",
    ".mp3": "audio/mp3",
    ".wav": "audio/wav",
    ".aiff": "audio/aiff",
    ".aif": "audio/aiff",
    ".ogg": "audio/ogg",
    ".flac": "audio/flac",
    ".opus": "audio/opus",
    ".webm": "audio/webm",
}

SYSTEM_INSTRUCTION = """
You are the sales-logging assistant for a busy phone repair and accessories shop
in Nouakchott, Mauritania. The speaker is a shop worker serving a customer.

The speech is usually a natural mix of English, French, Arabic, and Hassaniya
Arabic. The same sentence can switch languages several times and may contain
local shop vocabulary, accents, and background noise.

Your only job is to transcribe the speech faithfully and extract the products
sold and repair services performed, with quantities and prices in MRU
(Mauritanian ouguiya, new ouguiya). Never translate the transcript. Never
convert currencies. Never invent products or prices. If no real sale is
mentioned, return an empty items list.
""".strip()

PROMPT = """
Listen to this audio clip and return the transcript plus every item sold or
repair service performed.

Transcript rules:
- Write exactly what was said, keeping the original language mix.
- Do not translate, summarise, correct, or add words.
- Leave out unintelligible fragments rather than guessing.

Item rules:
- item_name: a short, clean sales label. Use French when the speaker used
  French, otherwise English. Examples: "Câble iPhone", "Chargeur Type-C",
  "Réparation port de charge", "Batterie iPhone 11", "Écran Samsung A14".
  Never put the quantity, price, or filler words in item_name.
- quantity: number of units sold. Use 1 when no quantity is stated.
- price: the TOTAL price in MRU for that line. If the speaker gives a unit
  price ("400 chacun", "400 each"), multiply it by quantity. If the speaker
  gives one total for a group ("deux câbles, 400"), use that total.
- Repair services are items too (charging port, screen, battery, software,
  unlocking, etc.).
- Understand numbers in all three languages: "mille cinq cents" = 1500,
  "deux mille" = 2000, "alf" = 1000, "khamsa mit" = 500.
- Ignore greetings, names, phone numbers, and small talk.
- If a price is genuinely missing, use 0 for that item instead of guessing.
- Split combined statements into separate items when they have separate prices.

Examples of the expected mapping:
- "Deux câbles iPhone 400 et réparé charging port 1500"
  => Câble iPhone (quantity 2, price 400) + Réparation port de charge
     (quantity 1, price 1500)
- "Chargeur Type-C mille cinq cents, une batterie iPhone 11 deux mille"
  => Chargeur Type-C (1, 1500) + Batterie iPhone 11 (1, 2000)
- "Battery for Samsung A14, 2500, and screen protector 300"
  => Batterie Samsung A14 (1, 2500) + Protection d'écran (1, 300)
""".strip()


class ExtractedItem(BaseModel):
    """One sold product or repair service extracted from the audio."""

    item_name: str = Field(
        description="Clean, short product or service name without quantity or price."
    )
    quantity: int = Field(
        default=1,
        ge=1,
        le=999,
        description="Number of units sold. Defaults to 1.",
    )
    price: float = Field(
        ge=0,
        description="Total line price in MRU for this quantity.",
    )


class VoiceSaleExtraction(BaseModel):
    """Structured output returned by Gemini."""

    transcript: str = Field(
        description="Verbatim transcript preserving the original language mix."
    )
    items: list[ExtractedItem] = Field(
        default_factory=list,
        description="Every distinct item or repair service in the clip.",
    )


class SaleRecord(BaseModel):
    """A row as stored in and returned from the Supabase sales table."""

    id: str
    item_name: str
    quantity: int
    price: float
    logged_by: str
    raw_transcript: str | None = None
    created_at: str | None = None


class LogVoiceSaleResponse(BaseModel):
    transcript: str
    items: list[SaleRecord]
    count: int


app = FastAPI(
    title="lazy API",
    version="1.0.0",
    description="Turn a spoken sale into structured Supabase rows.",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=ALLOWED_ORIGINS,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


if not SHOP_PIN:
    logger.warning(
        "SHOP_PIN is not set. /log-voice-sale will accept requests without a PIN."
    )


@lru_cache(maxsize=1)
def get_gemini_client() -> genai.Client:
    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError("GEMINI_API_KEY is not configured.")
    return genai.Client(
        api_key=api_key,
        http_options=types.HttpOptions(timeout=60_000),
    )


@lru_cache(maxsize=1)
def get_supabase_client() -> Client:
    url = os.getenv("SUPABASE_URL", "").strip()
    service_key = os.getenv("SUPABASE_SERVICE_ROLE_KEY", "").strip()
    if not url or not service_key:
        raise RuntimeError(
            "SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be configured."
        )
    return create_client(url, service_key)


def _check_pin(provided_pin: str | None) -> None:
    if not SHOP_PIN:
        return
    if not provided_pin or not secrets.compare_digest(provided_pin, SHOP_PIN):
        raise HTTPException(
            status_code=401,
            detail="Invalid or missing X-Shop-Pin header.",
        )


def _audio_mime_type(filename: str | None, content_type: str | None) -> str:
    suffix = Path(filename or "").suffix.lower()
    mime = AUDIO_MIME_TYPES.get(suffix)
    if mime:
        return mime
    if content_type and content_type.lower().startswith("audio/"):
        return content_type.lower()
    raise HTTPException(
        status_code=415,
        detail="Unsupported audio format. Send an .m4a, .aac, .mp3, or .wav file.",
    )


def _extract_sale(audio_bytes: bytes, mime_type: str) -> VoiceSaleExtraction:
    """Call Gemini and return validated structured output."""
    client = get_gemini_client()
    contents = [
        types.Part.from_bytes(data=audio_bytes, mime_type=mime_type),
        types.Part.from_text(text=PROMPT),
    ]
    config = types.GenerateContentConfig(
        system_instruction=SYSTEM_INSTRUCTION,
        temperature=0.1,
        response_mime_type="application/json",
        response_schema=VoiceSaleExtraction,
    )

    last_error: Exception | None = None
    for attempt in range(2):
        try:
            response = client.models.generate_content(
                model=GEMINI_MODEL,
                contents=contents,
                config=config,
            )
            parsed = response.parsed
            if isinstance(parsed, VoiceSaleExtraction):
                return parsed
            if isinstance(parsed, dict):
                return VoiceSaleExtraction.model_validate(parsed)

            text = (response.text or "").strip()
            if not text:
                raise ValueError("Gemini returned no text.")
            return VoiceSaleExtraction.model_validate_json(text)
        except (ValidationError, ValueError) as exc:
            # A malformed response is worth one more try; schema violations can
            # happen when the model gets confused by heavy code-switching.
            last_error = exc
            logger.warning(
                "Gemini returned an invalid extraction (attempt %d): %s",
                attempt + 1,
                exc,
            )
            if attempt == 0:
                time.sleep(0.8)
        except Exception as exc:  # noqa: BLE001 - upstream SDK has many error types
            last_error = exc
            logger.warning(
                "Gemini request failed (attempt %d): %s", attempt + 1, exc
            )
            if attempt == 0:
                time.sleep(1.2)

    raise RuntimeError("Gemini could not process the audio.") from last_error


def _insert_items(
    items: list[ExtractedItem],
    logged_by: str,
    transcript: str,
) -> list[dict[str, Any]]:
    rows = [
        {
            "item_name": item.item_name.strip()[:120],
            "quantity": max(1, min(int(item.quantity), 999)),
            "price": round(max(0.0, min(float(item.price), 9_999_999.99)), 2),
            "logged_by": logged_by,
            "raw_transcript": transcript,
        }
        for item in items
        if item.item_name.strip()
    ]
    if not rows:
        return []

    response = get_supabase_client().table("sales").insert(rows).execute()
    return response.data or []


def _clean_extraction(extraction: VoiceSaleExtraction) -> VoiceSaleExtraction:
    cleaned_items: list[ExtractedItem] = []
    for item in extraction.items:
        name = " ".join(item.item_name.split()).strip()
        if not name:
            continue
        cleaned_items.append(
            ExtractedItem(
                item_name=name[:120],
                quantity=max(1, min(int(item.quantity), 999)),
                price=round(max(0.0, min(float(item.price), 9_999_999.99)), 2),
            )
        )
    return VoiceSaleExtraction(
        transcript=extraction.transcript.strip(),
        items=cleaned_items,
    )


@app.get("/health")
def health() -> dict[str, Any]:
    return {
        "status": "ok",
        "gemini_configured": bool(os.getenv("GEMINI_API_KEY", "").strip()),
        "supabase_configured": bool(
            os.getenv("SUPABASE_URL", "").strip()
            and os.getenv("SUPABASE_SERVICE_ROLE_KEY", "").strip()
        ),
        "pin_required": bool(SHOP_PIN),
        "model": GEMINI_MODEL,
        "time": datetime.now(timezone.utc).isoformat(),
    }


@app.post("/log-voice-sale", response_model=LogVoiceSaleResponse)
async def log_voice_sale(
    logged_by: str = Form(...),
    audio: UploadFile = File(...),
    x_shop_pin: str | None = Header(default=None, alias="X-Shop-Pin"),
) -> LogVoiceSaleResponse:
    started = time.perf_counter()
    _check_pin(x_shop_pin)

    seller = " ".join(logged_by.split()).strip()[:60]
    if not seller:
        raise HTTPException(status_code=422, detail="logged_by must not be empty.")

    mime_type = _audio_mime_type(audio.filename, audio.content_type)

    try:
        audio_bytes = await audio.read()
    finally:
        await audio.close()

    if not audio_bytes:
        raise HTTPException(status_code=422, detail="The audio file is empty.")
    if len(audio_bytes) > MAX_AUDIO_BYTES:
        raise HTTPException(
            status_code=413,
            detail=f"Audio is too large. Maximum is {MAX_AUDIO_BYTES // (1024 * 1024)} MB.",
        )

    try:
        extraction = await run_in_threadpool(_extract_sale, audio_bytes, mime_type)
    except RuntimeError as exc:
        logger.exception("Gemini extraction failed")
        raise HTTPException(
            status_code=502,
            detail="Could not understand the audio. Please try again.",
        ) from exc
    except Exception as exc:  # noqa: BLE001
        logger.exception("Unexpected Gemini failure")
        raise HTTPException(
            status_code=502,
            detail="Could not understand the audio. Please try again.",
        ) from exc

    extraction = _clean_extraction(extraction)

    try:
        inserted = await run_in_threadpool(
            _insert_items,
            extraction.items,
            seller,
            extraction.transcript,
        )
    except RuntimeError as exc:
        logger.exception("Supabase is not configured")
        raise HTTPException(
            status_code=503,
            detail="The server is not configured correctly.",
        ) from exc
    except Exception as exc:  # noqa: BLE001
        logger.exception("Could not save the sale to Supabase")
        raise HTTPException(
            status_code=502,
            detail="Sale was understood but could not be saved. Please retry.",
        ) from exc

    elapsed_ms = round((time.perf_counter() - started) * 1000)
    logger.info(
        "Logged %d item(s) for %s from %.1f KB audio in %d ms",
        len(inserted),
        seller,
        len(audio_bytes) / 1024,
        elapsed_ms,
    )

    items = [SaleRecord.model_validate(row) for row in inserted]
    return LogVoiceSaleResponse(
        transcript=extraction.transcript,
        items=items,
        count=len(items),
    )
