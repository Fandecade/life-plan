from datetime import datetime
from typing import List
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..db import get_session
from ..deps import current_user, fmt_dt
from ..models import Device, User
from ..schemas import DeviceIn, DeviceOut

router = APIRouter(prefix="/devices", tags=["devices"])


def _out(device: Device) -> DeviceOut:
    return DeviceOut(
        id=device.id,
        name=device.name,
        platform=device.platform,
        last_seen_at=fmt_dt(device.last_seen_at),
    )


@router.get("", response_model=List[DeviceOut])
async def list_devices(
    user: User = Depends(current_user),
    session: AsyncSession = Depends(get_session),
):
    rows = (
        await session.execute(
            select(Device).where(Device.user_id == user.id).order_by(Device.id)
        )
    ).scalars().all()
    return [_out(device) for device in rows]


@router.post("", response_model=DeviceOut)
async def register_device(
    body: DeviceIn,
    user: User = Depends(current_user),
    session: AsyncSession = Depends(get_session),
):
    device = Device(
        id=str(uuid4()),
        user_id=user.id,
        name=body.name.strip(),
        platform=body.platform.strip(),
        last_seen_at=datetime.utcnow(),
    )
    session.add(device)
    await session.commit()
    return _out(device)


@router.delete("/{device_id}")
async def delete_device(
    device_id: str,
    user: User = Depends(current_user),
    session: AsyncSession = Depends(get_session),
):
    device = await session.get(Device, device_id)
    if device is None or device.user_id != user.id:
        raise HTTPException(status_code=404, detail="设备不存在")
    await session.delete(device)
    await session.commit()
    return {"ok": True}