"""
AWS Lambda Thumbnail Generator for Project TicketDesk.

Triggered by S3 ObjectCreated events on the `uploads/` prefix.
Downloads image uploads, generates an aspect-ratio-preserving PNG thumbnail,
and writes it back to the same bucket under `thumbnails/<relative_path>.png`.

Recursion safety:
- Never writes back into `uploads/`.
- Explicitly ignores keys outside `UPLOADS_PREFIX` and directory markers.
"""

from __future__ import annotations

import io
import json
import logging
import os
import urllib.parse
from typing import Any

import boto3
from PIL import Image, ImageOps, UnidentifiedImageError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

s3_client = boto3.client("s3")

UPLOADS_PREFIX = os.environ.get("UPLOADS_PREFIX", "uploads/")
THUMBNAILS_PREFIX = os.environ.get("THUMBNAILS_PREFIX", "thumbnails/")
THUMBNAIL_MAX_SIZE = int(os.environ.get("THUMBNAIL_MAX_SIZE", "256"))
SUPPORTED_CONTENT_TYPES = {
    "image/png",
    "image/jpeg",
    "image/webp",
    "image/gif",
}


def build_thumbnail_key(source_key: str) -> str:
    """Maps `uploads/<rel>` to `thumbnails/<rel>.png` (matching backend metadata)."""
    normalized_uploads = UPLOADS_PREFIX if UPLOADS_PREFIX.endswith("/") else f"{UPLOADS_PREFIX}/"
    normalized_thumbs = (
        THUMBNAILS_PREFIX if THUMBNAILS_PREFIX.endswith("/") else f"{THUMBNAILS_PREFIX}/"
    )
    relative = source_key[len(normalized_uploads):]
    return f"{normalized_thumbs}{relative}.png"


def generate_thumbnail_bytes(image_bytes: bytes, max_size: int = THUMBNAIL_MAX_SIZE) -> bytes:
    """Resizes an image in memory while preserving orientation and aspect ratio."""
    with Image.open(io.BytesIO(image_bytes)) as img:
        # Respect EXIF orientation tags from mobile screenshots/photos
        img = ImageOps.exif_transpose(img)
        if img.mode not in ("RGB", "RGBA"):
            img = img.convert("RGBA" if "transparency" in img.info else "RGB")
        img.thumbnail((max_size, max_size), Image.Resampling.LANCZOS)

        output = io.BytesIO()
        img.save(output, format="PNG", optimize=True)
        return output.getvalue()


def process_record(record: dict[str, Any], client=None) -> dict[str, Any]:
    """Processes a single S3 event notification record."""
    s3 = client or s3_client
    bucket = record["s3"]["bucket"]["name"]
    raw_key = record["s3"]["object"]["key"]
    key = urllib.parse.unquote_plus(raw_key)

    normalized_uploads = UPLOADS_PREFIX if UPLOADS_PREFIX.endswith("/") else f"{UPLOADS_PREFIX}/"
    if not key.startswith(normalized_uploads) or key.endswith("/"):
        return {"status": "skipped", "reason": "outside_uploads_prefix", "key": key}

    obj = s3.get_object(Bucket=bucket, Key=key)
    content_type = (obj.get("ContentType") or "").split(";")[0].strip().lower()
    if content_type and content_type not in SUPPORTED_CONTENT_TYPES:
        return {"status": "skipped", "reason": "unsupported_content_type", "key": key}

    body = obj["Body"].read()
    try:
        thumb_bytes = generate_thumbnail_bytes(body)
    except UnidentifiedImageError:
        return {"status": "skipped", "reason": "not_an_image", "key": key}

    thumb_key = build_thumbnail_key(key)
    s3.put_object(
        Bucket=bucket,
        Key=thumb_key,
        Body=thumb_bytes,
        ContentType="image/png",
        ServerSideEncryption="AES256",
        CacheControl="private, max-age=3600",
    )

    return {"status": "created", "sourceKey": key, "thumbnailKey": thumb_key}


def handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    """AWS Lambda entrypoint."""
    results = []
    for record in event.get("Records", []):
        result = process_record(record)
        logger.info(json.dumps(result))
        results.append(result)
    return {"processed": len(results), "results": results}
