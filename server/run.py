"""宝塔 Python 项目启动入口：加载 .env 后以 uvicorn 启动。

宝塔「启动方式=python」时把「启动文件/文件夹」指向本文件即可。
"""

import os
import sys

import uvicorn

BASE = os.path.dirname(os.path.abspath(__file__))


def load_env(path: str) -> None:
    if not os.path.exists(path):
        return
    with open(path, "r", encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            os.environ.setdefault(key.strip(), value.strip())


load_env(os.path.join(BASE, ".env"))
os.environ.setdefault(
    "DATABASE_URL", "sqlite+aiosqlite:///" + os.path.join(BASE, "dev.db")
)
os.environ.setdefault("SYNC_SECRET", "dev-secret-change-me")

if BASE not in sys.path:
    sys.path.insert(0, BASE)

if __name__ == "__main__":
    uvicorn.run("app.main:app", host="0.0.0.0", port=8787)