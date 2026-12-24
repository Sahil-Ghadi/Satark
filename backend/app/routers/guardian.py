import json
import secrets
import sqlite3
import time
from pathlib import Path
from typing import List, Optional
from fastapi import APIRouter, HTTPException, Header, Query, Request
from pydantic import BaseModel, Field

from app.config import settings
from app.services.redact import defang_urls, redact_pii

router = APIRouter(prefix="/guardian", tags=["Guardian Family Handoff"])

_DB_PATH = Path(settings.BASE_DIR) / "data" / "guardian_shares.db"


def _get_conn() -> sqlite3.Connection:
    _DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(_DB_PATH), timeout=5.0)
    conn.row_factory = sqlite3.Row
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS guardian_shares (
            share_id TEXT PRIMARY KEY,
            revoke_token TEXT NOT NULL,
            requester_label TEXT,
            verdict_code TEXT NOT NULL,
            verdict_hi TEXT NOT NULL,
            verdict_en TEXT NOT NULL,
            requested_action_hi TEXT NOT NULL,
            requested_action_en TEXT NOT NULL,
            one_next_step_hi TEXT NOT NULL,
            one_next_step_en TEXT NOT NULL,
            defanged_domains TEXT NOT NULL,
            created_at REAL NOT NULL,
            expires_at REAL NOT NULL,
            viewed_at REAL,
            acknowledged_at REAL,
            ack_action TEXT,
            ack_note TEXT,
            revoked INTEGER NOT NULL DEFAULT 0
        )
        """
    )
    columns = {row[1] for row in conn.execute("PRAGMA table_info(guardian_shares)")}
    if "localized_json" not in columns:
        conn.execute("ALTER TABLE guardian_shares ADD COLUMN localized_json TEXT NOT NULL DEFAULT '{}'")
    return conn


class GuardianShareCreateRequest(BaseModel):
    requester_label: Optional[str] = Field(default=None, max_length=40, description="Optional label e.g. 'Papa' or 'Maa'")
    verdict_code: str = Field(..., max_length=32)
    verdict_hi: str = Field(..., max_length=160)
    verdict_en: str = Field(..., max_length=160)
    verdict_mr: str = Field(default="", max_length=160)
    requested_action_hi: str = Field(..., max_length=300)
    requested_action_en: str = Field(..., max_length=300)
    requested_action_mr: str = Field(default="", max_length=300)
    one_next_step_hi: str = Field(..., max_length=400)
    one_next_step_en: str = Field(..., max_length=400)
    one_next_step_mr: str = Field(default="", max_length=400)
    defanged_domains: List[str] = Field(default_factory=list, max_length=5)


class GuardianShareCreateResponse(BaseModel):
    share_id: str
    revoke_token: str
    share_path: str
    expires_at: float
    status: str  # "shared" (never claims delivered until observed)


class GuardianAckRequest(BaseModel):
    action: str = Field(
        default="will_call",
        description="Observed guardian response: 'will_call' | 'do_not_open' | 'will_check'",
    )
    note: Optional[str] = Field(default=None, max_length=140)


def _compute_status(row: sqlite3.Row) -> str:
    if row["revoked"]:
        return "revoked"
    if time.time() > row["expires_at"]:
        return "expired"
    if row["acknowledged_at"]:
        return "acknowledged"
    if row["viewed_at"]:
        return "viewed"
    return "shared"


@router.post("/share", response_model=GuardianShareCreateResponse)
async def create_guardian_share(payload: GuardianShareCreateRequest):
    """Creates an expiring, revocable redacted summary link for a trusted family member.
    Omits raw message text, credentials, and clickable suspicious links.
    """
    share_id = secrets.token_urlsafe(10)
    revoke_token = secrets.token_urlsafe(16)
    now = time.time()
    expires_at = now + settings.GUARDIAN_SHARE_TTL_SECONDS

    # Defense-in-depth: redact & defang all stored summary fields
    safe_domains = [defang_urls(redact_pii(d))[:120] for d in payload.defanged_domains[:5]]
    requester = redact_pii(payload.requester_label or "").strip()[:40] or None

    with _get_conn() as conn:
        conn.execute(
            """
            INSERT INTO guardian_shares (
                share_id, revoke_token, requester_label,
                verdict_code, verdict_hi, verdict_en,
                requested_action_hi, requested_action_en,
                one_next_step_hi, one_next_step_en,
                defanged_domains, created_at, expires_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                share_id,
                revoke_token,
                requester,
                payload.verdict_code,
                redact_pii(payload.verdict_hi),
                redact_pii(payload.verdict_en),
                defang_urls(redact_pii(payload.requested_action_hi)),
                defang_urls(redact_pii(payload.requested_action_en)),
                defang_urls(redact_pii(payload.one_next_step_hi)),
                defang_urls(redact_pii(payload.one_next_step_en)),
                json.dumps(safe_domains),
                now,
                expires_at,
            ),
        )

        localized = {key: defang_urls(redact_pii(value)) for key, value in payload.model_dump().items()
                     if key.endswith("_mr") and isinstance(value, str)}
        conn.execute("UPDATE guardian_shares SET localized_json=? WHERE share_id=?", (json.dumps(localized), share_id))

    return GuardianShareCreateResponse(
        share_id=share_id,
        revoke_token=revoke_token,
        share_path=f"satark://family/{share_id}",
        expires_at=expires_at,
        status="shared",
    )


@router.get("/share/{share_id}")
async def get_guardian_share(share_id: str, mark_viewed: bool = Query(default=True)):
    """Fetches a redacted guardian summary. Records viewed_at ONLY when opened by the family member."""
    with _get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM guardian_shares WHERE share_id = ?",
            (share_id,),
        ).fetchone()
        if not row or row["revoked"]:
            raise HTTPException(status_code=404, detail="This family help link was revoked or does not exist.")
        if time.time() > row["expires_at"]:
            raise HTTPException(status_code=410, detail="This family help link has expired.")

        viewed_at = row["viewed_at"]
        if mark_viewed and viewed_at is None:
            viewed_at = time.time()
            conn.execute(
                "UPDATE guardian_shares SET viewed_at = ? WHERE share_id = ?",
                (viewed_at, share_id),
            )

        status = "acknowledged" if row["acknowledged_at"] else ("viewed" if viewed_at else "shared")
        return {
            **json.loads(row["localized_json"]),
            "share_id": row["share_id"],
            "requester_label": row["requester_label"],
            "verdict_code": row["verdict_code"],
            "verdict_hi": row["verdict_hi"],
            "verdict_en": row["verdict_en"],
            "requested_action_hi": row["requested_action_hi"],
            "requested_action_en": row["requested_action_en"],
            "one_next_step_hi": row["one_next_step_hi"],
            "one_next_step_en": row["one_next_step_en"],
            "defanged_domains": json.loads(row["defanged_domains"]),
            "status": status,
            "created_at": row["created_at"],
            "expires_at": row["expires_at"],
            "viewed_at": viewed_at,
            "acknowledged_at": row["acknowledged_at"],
            "ack_action": row["ack_action"],
            "ack_note": row["ack_note"],
        }


@router.post("/share/{share_id}/ack")
async def acknowledge_guardian_share(share_id: str, payload: GuardianAckRequest):
    """Records an explicit, observed acknowledgment from the family member (e.g. 'I'll call you')."""
    allowed_actions = {"will_call", "do_not_open", "will_check"}
    action = payload.action if payload.action in allowed_actions else "will_call"
    clean_note = defang_urls(redact_pii((payload.note or "").strip()))[:140] or None

    with _get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM guardian_shares WHERE share_id = ?",
            (share_id,),
        ).fetchone()
        if not row or row["revoked"]:
            raise HTTPException(status_code=404, detail="This family help link was revoked or does not exist.")
        if time.time() > row["expires_at"]:
            raise HTTPException(status_code=410, detail="This family help link has expired.")

        now = time.time()
        viewed_at = row["viewed_at"] or now
        conn.execute(
            """
            UPDATE guardian_shares
            SET viewed_at = ?, acknowledged_at = ?, ack_action = ?, ack_note = ?
            WHERE share_id = ?
            """,
            (viewed_at, now, action, clean_note, share_id),
        )

    return {
        "share_id": share_id,
        "status": "acknowledged",
        "ack_action": action,
        "ack_note": clean_note,
        "acknowledged_at": now,
    }


@router.get("/share/{share_id}/status")
async def get_guardian_share_status(share_id: str):
    """Allows the original user to poll for real observed receipt/acknowledgment status."""
    with _get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM guardian_shares WHERE share_id = ?",
            (share_id,),
        ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Share link not found.")
        return {
            "share_id": row["share_id"],
            "status": _compute_status(row),
            "viewed_at": row["viewed_at"],
            "acknowledged_at": row["acknowledged_at"],
            "ack_action": row["ack_action"],
            "ack_note": row["ack_note"],
            "expires_at": row["expires_at"],
        }


@router.delete("/share/{share_id}")
async def revoke_guardian_share(share_id: str, revoke_token: str = Header(..., alias="X-Satark-Revoke-Token")):
    """Revokes a shared family summary immediately using its revoke token."""
    with _get_conn() as conn:
        row = conn.execute(
            "SELECT revoke_token FROM guardian_shares WHERE share_id = ?",
            (share_id,),
        ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Share link not found.")
        if not secrets.compare_digest(row["revoke_token"], revoke_token):
            raise HTTPException(status_code=403, detail="Invalid revoke token.")
        conn.execute(
            "UPDATE guardian_shares SET revoked = 1 WHERE share_id = ?",
            (share_id,),
        )
    return {"share_id": share_id, "status": "revoked"}
