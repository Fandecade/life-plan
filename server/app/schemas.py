from typing import List, Optional

from pydantic import BaseModel, Field


class AuthIn(BaseModel):
    email: str
    password: str


class UserOut(BaseModel):
    id: str
    email: str


class TokenOut(BaseModel):
    user: UserOut
    access_token: str
    refresh_token: str


class RefreshIn(BaseModel):
    refresh_token: str


class DeviceIn(BaseModel):
    name: str = ""
    platform: str = ""


class DeviceOut(BaseModel):
    id: str
    name: str
    platform: str
    last_seen_at: Optional[str] = None


class ChangeIn(BaseModel):
    client_change_id: str
    entity: str
    entity_id: str
    op: str = "update"
    base_version: int = 0
    payload: str = "{}"
    updated_at: str
    deleted_at: Optional[str] = None


class PushIn(BaseModel):
    device_id: Optional[str] = None
    schema_version: int = 1
    changes: List[ChangeIn] = Field(default_factory=list)


class AcceptedOut(BaseModel):
    entity: str
    entity_id: str
    version: int


class ConflictOut(BaseModel):
    entity: str
    entity_id: str
    server_version: int
    server_payload: str
    reason: str


class PushOut(BaseModel):
    accepted: List[AcceptedOut]
    conflicts: List[ConflictOut]


class ChangeOut(BaseModel):
    version: int
    entity: str
    entity_id: str
    op: str
    payload: str
    updated_at: str
    deleted_at: Optional[str] = None


class PullOut(BaseModel):
    changes: List[ChangeOut]
    next_version: int
    has_more: bool


class SnapshotOut(BaseModel):
    records: List[ChangeOut]
    next_version: int
    has_more: bool


class StateOut(BaseModel):
    server_version: int
    record_count: int