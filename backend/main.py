"""
কৃষকের বন্ধু — Backend (FastAPI + SQLite)

কাজ:
  1. মোবাইল অ্যাপ অনলাইন হলে নির্ণয়ের রেকর্ড sync করে  (POST /api/diagnoses/batch)
  2. রোগ-তথ্য (প্রতিকার) কেন্দ্রীয়ভাবে আপডেট করে অ্যাপে পাঠায় (GET/PUT /api/treatments)
  3. Admin dashboard: কোন রোগ কতবার ধরা পড়েছে, দিনভিত্তিক হিসাব (/admin)

চালানো:
  pip install -r requirements.txt
  uvicorn main:app --host 0.0.0.0 --port 8000
"""
import json
import secrets
from threading import Lock
from io import BytesIO
import numpy as np
from PIL import Image, ImageOps
from ai_edge_litert.interpreter import Interpreter
from fastapi import Depends, Request
from fastapi.security import HTTPBasic, HTTPBasicCredentials
from starlette.concurrency import run_in_threadpool
import os
import sqlite3
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import List, Optional

from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, RedirectResponse
from pydantic import BaseModel, Field

BASE = Path(__file__).resolve().parent
DB_PATH = Path(os.getenv("KB_DB", BASE / "data" / "krishoker_bondhu.db"))
DB_PATH.parent.mkdir(parents=True, exist_ok=True)
TREATMENTS_PATH = DB_PATH.parent / "diseases.json"
if not TREATMENTS_PATH.exists():
    TREATMENTS_PATH.write_bytes((BASE / "data/diseases.json").read_bytes())
ADMIN_TOKEN = os.getenv("KB_ADMIN_TOKEN", "")

CLASSES = ["Bacterial_Leaf_Blight", "Brown_Spot", "Leaf_Blast", "Sheath_Blight",
           "Tungro", "Healthy", "Not_Rice"]

app = FastAPI(title="Krishoker Bondhu API", version="1.0.0",
              description="ধানের পাতার রোগ শনাক্তকরণ অ্যাপের backend")
def admin(c: HTTPBasicCredentials = Depends(HTTPBasic())):
    if not ADMIN_TOKEN or c.username != "admin" or not secrets.compare_digest(c.password.encode(), ADMIN_TOKEN.encode()):
        raise HTTPException(401, "Unauthorized", headers={"WWW-Authenticate":"Basic"})


# ---------------------------------------------------------------- database
@contextmanager
def db():
    con = sqlite3.connect(DB_PATH)
    con.row_factory = sqlite3.Row
    try:
        yield con
        con.commit()
    finally:
        con.close()


def init_db():
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    with db() as con:
        con.execute("""
            CREATE TABLE IF NOT EXISTS diagnoses (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                device_id   TEXT    NOT NULL,
                client_id   INTEGER NOT NULL,
                label       TEXT    NOT NULL,
                confidence  REAL    NOT NULL,
                is_unknown  INTEGER NOT NULL,
                created_at  TEXT    NOT NULL,
                received_at TEXT    NOT NULL,
                UNIQUE(device_id, client_id)
            )""")


init_db()


# ---------------------------------------------------------------- schemas
class DiagnosisIn(BaseModel):
    client_id: int = Field(ge=0, le=2**63-1)
    label: str
    confidence: float = Field(ge=0, le=1)
    is_unknown: bool
    created_at: str = Field(max_length=48)


class BatchIn(BaseModel):
    device_id: str = Field(min_length=4, max_length=64)
    items: List[DiagnosisIn]


class BatchOut(BaseModel):
    received: int
    inserted: int


# ---------------------------------------------------------------- API
@app.get("/", include_in_schema=False)
def root():
    return FileResponse(BASE / "static/index.html")


@app.get("/api/health")
def health():
    return {"status": "ok", "time": datetime.now(timezone.utc).isoformat()}


@app.post("/api/diagnoses/batch", response_model=BatchOut)
def upload_batch(batch: BatchIn):
    now = datetime.now(timezone.utc).isoformat()
    inserted = 0
    with db() as con:
        for it in batch.items:
            if it.label not in CLASSES:
                raise HTTPException(422, f"অজানা label: {it.label}")
            cur = con.execute(
                "INSERT OR IGNORE INTO diagnoses(device_id, client_id, label, confidence, is_unknown, created_at, received_at) "
                "VALUES (?,?,?,?,?,?,?)",
                (batch.device_id, it.client_id, it.label, it.confidence, int(it.is_unknown), it.created_at, now))
            inserted += cur.rowcount
    return BatchOut(received=len(batch.items), inserted=inserted)


@app.get("/api/diagnoses", dependencies=[Depends(admin)])
def list_diagnoses(limit: int = 100):
    with db() as con:
        rows = con.execute("SELECT * FROM diagnoses ORDER BY created_at DESC LIMIT ?", (min(limit, 1000),)).fetchall()
    return [dict(r) for r in rows]


@app.get("/api/stats", dependencies=[Depends(admin)])
def stats():
    with db() as con:
        total = con.execute("SELECT COUNT(*) FROM diagnoses").fetchone()[0]
        devices = con.execute("SELECT COUNT(DISTINCT device_id) FROM diagnoses").fetchone()[0]
        unknown = con.execute("SELECT COUNT(*) FROM diagnoses WHERE is_unknown = 1").fetchone()[0]
        by_label = con.execute(
            "SELECT label, COUNT(*) AS n, AVG(confidence) AS avg_conf FROM diagnoses "
            "WHERE is_unknown = 0 GROUP BY label ORDER BY n DESC").fetchall()
        by_day = con.execute(
            "SELECT substr(created_at, 1, 10) AS day, COUNT(*) AS n FROM diagnoses "
            "GROUP BY day ORDER BY day DESC LIMIT 14").fetchall()
    return {"total": total, "devices": devices, "unknown": unknown,
            "by_label": [dict(r) for r in by_label], "by_day": [dict(r) for r in by_day][::-1]}


@app.get("/api/treatments")
def get_treatments():
    return json.loads(TREATMENTS_PATH.read_text(encoding="utf-8"))


@app.put("/api/treatments")
def update_treatments(payload: dict, x_admin_token: Optional[str] = Header(default=None)):
    if not ADMIN_TOKEN or x_admin_token != ADMIN_TOKEN:
        raise HTTPException(401, "Admin token ভুল")
    if not isinstance(payload.get("diseases"), dict):
        raise HTTPException(422, "'diseases' অংশ পাওয়া যায়নি")
    current = json.loads(TREATMENTS_PATH.read_text(encoding="utf-8"))
    payload["version"] = int(current.get("version", 0)) + 1   # অ্যাপ নতুন version দেখে আপডেট নেবে
    tmp = TREATMENTS_PATH.with_suffix(".tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(TREATMENTS_PATH)
    return {"ok": True, "version": payload["version"]}


@app.get("/admin", dependencies=[Depends(admin)], include_in_schema=False)
def admin_page():
    return FileResponse(BASE / "static" / "admin.html")

assets = BASE.parent / "app/assets/models"
info = json.loads((assets / "model_info.json").read_text(encoding="utf8"))
assert info["classes"] == CLASSES
engine = Interpreter(model_path=str(assets / "krishoker_bondhu.tflite"), num_threads=1)
engine.allocate_tensors()
inp = engine.get_input_details()[0]["index"]
prob = next(t["index"] for t in engine.get_output_details() if list(t["shape"]) == [1,len(CLASSES)])
lock = Lock()

def predict(raw):
    with lock:
        try:
            with Image.open(BytesIO(raw), formats=["JPEG","PNG","WEBP"]) as im:
                if im.width * im.height > 16000000:
                    raise HTTPException(413, "ছবি ১৬ মেগাপিক্সেলের মধ্যে রাখুন।")
                size = info["input_size"]
                rgb = ImageOps.exif_transpose(im).convert("RGB").resize((size,size),Image.Resampling.BILINEAR)
        except (ValueError, OSError, Image.DecompressionBombError, SyntaxError):
            raise HTTPException(400, "সঠিক JPG, PNG বা WebP ছবি দিন।")
        if np.max(np.std(np.asarray(rgb), axis=(0,1))) < 2:
            raise HTTPException(422, "ছবিতে বিস্তারিত বোঝা যাচ্ছে না। পরিষ্কার ছবি দিন।")
        engine.set_tensor(inp,np.asarray(rgb,dtype=np.float32)[None])
        engine.invoke()
        scores = engine.get_tensor(prob)[0]
    i = int(scores.argmax())
    confidence = float(scores[i])
    label = CLASSES[i]
    unknown = i == info["not_rice_index"] or confidence < info["threshold"]
    return dict(label=label, confidence=confidence, is_unknown=unknown,
                name="নিশ্চিতভাবে শনাক্ত করা যায়নি" if unknown else info["classes_bn"][label],
                details=None if unknown else get_treatments()["diseases"].get(label))

@app.post("/api/predict")
async def classify(request: Request):
    data = bytearray()
    async for chunk in request.stream():
        if len(data)+len(chunk)>6000000:
            raise HTTPException(413, "৬ MB-এর ছোট ছবি দিন।")
        data.extend(chunk)
    return await run_in_threadpool(predict, data)
