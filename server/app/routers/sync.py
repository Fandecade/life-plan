import json
from datetime import datetime
from typing import List

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..db import get_session
from ..deps import current_user, fmt_dt, parse_dt
from ..models import Change, Device, Record, User
from ..schemas import (
    AcceptedOut,
    ChangeOut,
    ConflictOut,
    PullOut,
    PushIn,
    PushOut,
    SnapshotOut,
    StateOut,
)

router = APIRouter(prefix="/sync", tags=["sync"])

CURRENT_SCHEMA_VERSION = 2


def _change_out(change: Change) -> ChangeOut:
    return ChangeOut(
        version=change.id,
        entity=change.entity,
        entity_id=change.entity_id,
        op=change.op,
        payload=change.payload,
        updated_at=fmt_dt(change.updated_at) or "",
        deleted_at=fmt_dt(change.deleted_at),
    )


def _is_completed(payload: str) -> bool:
    try:
        return bool(json.loads(payload or "{}").get("isCompleted"))
    except Exception:
        return False


@router.post("/push", response_model=PushOut)
async def push(
    body: PushIn,
    user: User = Depends(current_user),
    session: AsyncSession = Depends(get_session),
):
    accepted: List[AcceptedOut] = []
    conflicts: List[ConflictOut] = []

    if body.schema_version < CURRENT_SCHEMA_VERSION:
        raise HTTPException(
            status_code=409,
            detail="客户端数据版本过旧，请先升级到支持能力树的新版本再同步",
        )

    if body.device_id:
        device = await session.get(Device, body.device_id)
        if device is not None and device.user_id == user.id:
            device.last_seen_at = datetime.utcnow()

    for item in body.changes:
        duplicate = (
            await session.execute(
                select(Change).where(
                    Change.user_id == user.id,
                    Change.client_change_id == item.client_change_id,
                )
            )
        ).scalar_one_or_none()
        if duplicate is not None:
            accepted.append(
                AcceptedOut(
                    entity=duplicate.entity,
                    entity_id=duplicate.entity_id,
                    version=duplicate.id,
                )
            )
            continue

        record = (
            await session.execute(
                select(Record).where(
                    Record.user_id == user.id,
                    Record.entity == item.entity,
                    Record.entity_id == item.entity_id,
                )
            )
        ).scalar_one_or_none()

        incoming_at = parse_dt(item.updated_at)
        if record is not None:
            # 完成优先：已完成不被非完成覆盖
            if _is_completed(record.payload) and not _is_completed(item.payload):
                conflicts.append(
                    ConflictOut(
                        entity=item.entity,
                        entity_id=item.entity_id,
                        server_version=record.version,
                        server_payload=record.payload,
                        reason="completed-priority",
                    )
                )
                continue
            if record.updated_at > incoming_at:
                conflicts.append(
                    ConflictOut(
                        entity=item.entity,
                        entity_id=item.entity_id,
                        server_version=record.version,
                        server_payload=record.payload,
                        reason="stale-client",
                    )
                )
                continue

        change = Change(
            user_id=user.id,
            entity=item.entity,
            entity_id=item.entity_id,
            op=item.op,
            payload=item.payload,
            updated_at=incoming_at,
            deleted_at=parse_dt(item.deleted_at) if item.deleted_at else None,
            client_change_id=item.client_change_id,
        )
        session.add(change)
        await session.flush()

        if record is None:
            record = Record(
                user_id=user.id,
                entity=item.entity,
                entity_id=item.entity_id,
            )
            session.add(record)
        record.payload = item.payload
        record.updated_at = incoming_at
        record.deleted_at = change.deleted_at
        record.version = change.id
        await session.flush()

        accepted.append(
            AcceptedOut(entity=item.entity, entity_id=item.entity_id, version=change.id)
        )

    await session.commit()
    return PushOut(accepted=accepted, conflicts=conflicts)


@router.get("/pull", response_model=PullOut)
async def pull(
    since: int = 0,
    limit: int = 200,
    user: User = Depends(current_user),
    session: AsyncSession = Depends(get_session),
):
    size = max(1, min(limit, 500))
    rows = (
        await session.execute(
            select(Change)
            .where(Change.user_id == user.id, Change.id > since)
            .order_by(Change.id)
            .limit(size)
        )
    ).scalars().all()
    next_version = rows[-1].id if rows else since
    return PullOut(
        changes=[_change_out(row) for row in rows],
        next_version=next_version,
        has_more=len(rows) >= size,
    )


@router.get("/full", response_model=SnapshotOut)
async def full(
    page: int = 0,
    size: int = 200,
    user: User = Depends(current_user),
    session: AsyncSession = Depends(get_session),
):
    limit = max(1, min(size, 500))
    rows = (
        await session.execute(
            select(Record)
            .where(Record.user_id == user.id)
            .order_by(Record.id)
            .offset(max(0, page) * limit)
            .limit(limit)
        )
    ).scalars().all()
    return SnapshotOut(
        records=[
            ChangeOut(
                version=row.version,
                entity=row.entity,
                entity_id=row.entity_id,
                op="delete" if row.deleted_at else "update",
                payload=row.payload,
                updated_at=fmt_dt(row.updated_at) or "",
                deleted_at=fmt_dt(row.deleted_at),
            )
            for row in rows
        ],
        next_version=0,
        has_more=len(rows) >= limit,
    )


@router.get("/state", response_model=StateOut)
async def state(
    user: User = Depends(current_user),
    session: AsyncSession = Depends(get_session),
):
    max_change = (
        await session.execute(
            select(func.max(Change.id)).where(Change.user_id == user.id)
        )
    ).scalar()
    count = (
        await session.execute(
            select(func.count(Record.id)).where(Record.user_id == user.id)
        )
    ).scalar()
    return StateOut(server_version=int(max_change or 0), record_count=int(count or 0))