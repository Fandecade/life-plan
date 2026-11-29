# 人生规划同步服务（P0）

Python 3.9+ / FastAPI / SQLAlchemy 2（async）/ SQLite（开发）或 PostgreSQL（生产）。

## 启动

```bash
cd server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
cp .env.example .env            # 可选：改 DATABASE_URL / SYNC_SECRET
DATABASE_URL=sqlite+aiosqlite:///./dev.db SYNC_SECRET=change-me \
  .venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8787
```

打开 <http://127.0.0.1:8787/docs> 可看自动生成的接口文档。

生产用 PostgreSQL：

```bash
export DATABASE_URL=postgresql+asyncpg://lifeplan:password@127.0.0.1:5432/lifeplan
export SYNC_SECRET=$(python3 -c "import secrets;print(secrets.token_urlsafe(48))")
.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8787 --workers 2
```

`docker-compose.yml` 提供 Postgres 16，可只起数据库。

## 自测（curl）

```bash
# 注册
curl -s -X POST http://127.0.0.1:8787/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"email":"me@example.com","password":"123456"}'

# 用返回的 access_token
TOKEN=...
# 推送一条任务变更
curl -s -X POST http://127.0.0.1:8787/sync/push \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"changes":[{"client_change_id":"c1","entity":"action_items","entity_id":"t1","op":"insert","payload":"{\"title\":\"写复盘\",\"isCompleted\":false}","updated_at":"2026-11-29T10:00:00Z"}]}'

# 拉取
curl -s "http://127.0.0.1:8787/sync/pull?since=0" -H "Authorization: Bearer $TOKEN"
```

## P0 已实现

- 邮箱注册 / 登录 / 刷新 token（scrypt 哈希 + HMAC 签名 token，仅标准库）
- 设备登记 / 列表 / 删除
- 变更推送（client_change_id 幂等、LWW、完成优先、stale 冲突）
- 增量拉取、全量分页、状态统计

## 说明

- `payload` 直接存客户端实体的 JSON 字符串，服务端不解析业务字段（仅 `isCompleted` 用于完成优先）。
- `changes.id` 即全局版本号，客户端只需保存一个 `last_pulled_version`。
- 当前用 `create_all` 建表；引入 Alembic 放到 P1。
- 删除是软删除（`deleted_at`），物理清理（90 天）放到 P1。