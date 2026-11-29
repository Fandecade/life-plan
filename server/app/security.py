"""密码哈希与签名 token：只依赖标准库，部署无需额外依赖。"""

import base64
import hashlib
import hmac
import json
import os
import secrets
import time
from typing import Optional

SECRET = os.environ.get("SYNC_SECRET", "dev-secret-change-me")
ACCESS_TTL = 15 * 60
REFRESH_TTL = 30 * 24 * 3600


PBKDF2_ROUNDS = 120000


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac(
        "sha256", password.encode("utf-8"), salt, PBKDF2_ROUNDS, dklen=32
    )
    return base64.b64encode(salt).decode() + "$" + base64.b64encode(digest).decode()


def verify_password(password: str, stored: str) -> bool:
    try:
        salt_b64, digest_b64 = stored.split("$", 1)
        salt = base64.b64decode(salt_b64)
        expected = base64.b64decode(digest_b64)
        actual = hashlib.pbkdf2_hmac(
            "sha256", password.encode("utf-8"), salt, PBKDF2_ROUNDS, dklen=32
        )
        return hmac.compare_digest(expected, actual)
    except Exception:
        return False


def _sign(data: bytes) -> str:
    digest = hmac.new(SECRET.encode("utf-8"), data, hashlib.sha256).digest()
    return base64.urlsafe_b64encode(digest).decode().rstrip("=")


def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def issue_token(user_id: str, typ: str, ttl: int) -> str:
    payload = json.dumps(
        {"sub": user_id, "typ": typ, "exp": int(time.time()) + ttl},
        separators=(",", ":"),
    ).encode("utf-8")
    return _b64(payload) + "." + _sign(payload)


def read_token(token: str, typ: str) -> Optional[str]:
    try:
        body, sig = token.split(".", 1)
        padded = body + "=" * (-len(body) % 4)
        payload = base64.urlsafe_b64decode(padded.encode())
        if not hmac.compare_digest(_sign(payload), sig):
            return None
        data = json.loads(payload)
        if data.get("typ") != typ or int(data.get("exp", 0)) < time.time():
            return None
        return str(data.get("sub") or "")
    except Exception:
        return None