from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..db import get_session
from ..models import User
from ..schemas import AuthIn, RefreshIn, TokenOut, UserOut
from ..security import (
    ACCESS_TTL,
    REFRESH_TTL,
    hash_password,
    issue_token,
    read_token,
    verify_password,
)

router = APIRouter(prefix="/auth", tags=["auth"])


def _tokens(user: User) -> TokenOut:
    return TokenOut(
        user=UserOut(id=user.id, email=user.email),
        access_token=issue_token(user.id, "access", ACCESS_TTL),
        refresh_token=issue_token(user.id, "refresh", REFRESH_TTL),
    )


@router.post("/register", response_model=TokenOut)
async def register(body: AuthIn, session: AsyncSession = Depends(get_session)):
    email = body.email.strip().lower()
    if "@" not in email:
        raise HTTPException(status_code=400, detail="邮箱格式不正确")
    if len(body.password) < 6:
        raise HTTPException(status_code=400, detail="密码至少 6 位")
    exists = (
        await session.execute(select(User).where(User.email == email))
    ).scalar_one_or_none()
    if exists is not None:
        raise HTTPException(status_code=409, detail="邮箱已注册")
    user = User(
        id=str(uuid4()),
        email=email,
        password_hash=hash_password(body.password),
    )
    session.add(user)
    await session.commit()
    return _tokens(user)


@router.post("/login", response_model=TokenOut)
async def login(body: AuthIn, session: AsyncSession = Depends(get_session)):
    email = body.email.strip().lower()
    user = (
        await session.execute(select(User).where(User.email == email))
    ).scalar_one_or_none()
    if user is None or not verify_password(body.password, user.password_hash):
        raise HTTPException(status_code=401, detail="邮箱或密码不正确")
    return _tokens(user)


@router.post("/refresh", response_model=TokenOut)
async def refresh(body: RefreshIn, session: AsyncSession = Depends(get_session)):
    user_id = read_token(body.refresh_token, "refresh")
    if not user_id:
        raise HTTPException(status_code=401, detail="刷新令牌无效")
    user = await session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=401, detail="账号不存在")
    return _tokens(user)