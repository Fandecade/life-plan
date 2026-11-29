from datetime import datetime, timezone
from typing import Optional

from fastapi import Depends, Header, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession

from .db import get_session
from .models import User
from .security import read_token


def parse_dt(text: str) -> datetime:
    value = text.strip().replace("Z", "+00:00")
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is not None:
        parsed = parsed.astimezone(timezone.utc).replace(tzinfo=None)
    return parsed


def fmt_dt(value: Optional[datetime]) -> Optional[str]:
    return None if value is None else value.replace(microsecond=0).isoformat() + "Z"


async def current_user(
    authorization: str = Header(default=""),
    session: AsyncSession = Depends(get_session),
) -> User:
    token = authorization[7:].strip() if authorization.startswith("Bearer ") else ""
    user_id = read_token(token, "access") if token else None
    if not user_id:
        raise HTTPException(status_code=401, detail="未登录或登录已过期")
    user = await session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=401, detail="账号不存在")
    return user