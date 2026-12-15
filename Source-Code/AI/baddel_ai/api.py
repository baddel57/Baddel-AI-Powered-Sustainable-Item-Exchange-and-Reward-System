"""FastAPI service for Baddel Integrated AI.

Production workflow:
- Upload 2–3 photographs of the same physical item.
- Full-image damage assessment.
- Locked deployment review policy.
"""

from __future__ import annotations

import os
import logging
import threading
from contextlib import asynccontextmanager
from typing import List

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.concurrency import run_in_threadpool

from . import SCHEMA_VERSION, __version__
from .pipeline import BaddelPipeline, InputError


MAX_BYTES = int(
    os.environ.get("BADDEL_MAX_UPLOAD_MB", "20")
) * 1024 * 1024

_state = {
    "pipe": None,
    "lock": threading.Lock(),
    "error": None
}


def get_pipeline() -> BaddelPipeline:
    if _state["pipe"] is None:
        _state["pipe"] = BaddelPipeline(
            device=os.environ.get("BADDEL_DEVICE")
        )

    return _state["pipe"]


@asynccontextmanager
async def lifespan(app: FastAPI):
    try:
        get_pipeline()
    except Exception:
        logging.getLogger(__name__).exception(
            "Model startup failed"
        )
        _state["error"] = "Models unavailable"

    yield


app = FastAPI(
    title="Baddel Integrated AI",
    version=__version__,
    lifespan=lifespan
)


@app.get("/health")
def health():
    pipe = _state["pipe"]
    ok = pipe is not None

    return {
        "status": "ok" if ok else "unavailable",
        "error": None if ok else _state["error"],
        "software_version": __version__,
        "schema_version": SCHEMA_VERSION,
        "model_integrity_verified": (
            pipe.integrity.get("all_ok") if ok else None
        ),
        "deployment": (
            pipe.cfg["deployment"] if ok else None
        )
    }


@app.get("/config")
def config():
    try:
        pipe = get_pipeline()
    except Exception:
        raise HTTPException(
            status_code=503,
            detail="Models unavailable"
        )

    return {
        "deployment": pipe.cfg["deployment"],
        "input_limits": pipe.cfg["input_modes"]["same_item"],
        "locked_original_settings": (
            pipe.cfg["locked_original_settings"]
        )
    }


@app.post("/analyze")
async def analyze(
    photos: List[UploadFile] = File(...)
):
    try:
        pipe = get_pipeline()
    except Exception:
        raise HTTPException(
            status_code=503,
            detail="Models unavailable"
        )

    deployment = pipe.cfg["deployment"]
    mode = deployment["mode"]
    limits = pipe.cfg["input_modes"][mode]

    if not (
        limits["min_images"]
        <= len(photos)
        <= limits["max_images"]
    ):
        raise HTTPException(
            status_code=400,
            detail="Upload 2–3 photographs of the same furniture item."
        )

    data, names = [], []

    for photo in photos:
        content = await photo.read(MAX_BYTES + 1)

        if len(content) > MAX_BYTES:
            raise HTTPException(
                status_code=413,
                detail="Image exceeds the upload size limit."
            )

        data.append(content)

        names.append(
            os.path.basename(
                photo.filename or f"image_{len(names) + 1}"
            )
        )

    def work():
        with _state["lock"]:
            return pipe.analyze(
                data,
                mode=mode,
                names=names,
                damage_strategy=deployment["damage_strategy"],
                review_policy=deployment["review_policy"]
            )

    try:
        return await run_in_threadpool(work)

    except InputError as exc:
        raise HTTPException(
            status_code=400,
            detail=str(exc)
        )

    except Exception:
        logging.getLogger(__name__).exception(
            "Integrated inference failed"
        )

        raise HTTPException(
            status_code=500,
            detail="Furniture assessment failed."
        )