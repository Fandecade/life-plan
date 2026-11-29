# 本地优先多端同步方案（P0）

状态：方案定稿并开工 P0。服务端选型 **Python + FastAPI + SQLAlchemy(async) + SQLite/PostgreSQL**。

## 定位

Hive 仍是唯一写入源；云端只存「变更日志 + 最新快照」。离线可写，联网后增量推拉；账号隔离，支持多用户与多设备。本地导入导出完全保留。

## 主链

```
本地写（Hive + syncStatus）
  → sync_outbox（entity, entityId, op, payload, updatedAt, baseVersion）
  → POST /sync/push（clientChangeId 幂等）
  → 服务端按 LWW 合并，分配单调 version（= changes.id）
  → GET  /sync/pull?since=<lastVersion>
  → 客户端应用远端变更（软删除同步为 tombstone）
  → 冲突进「同步冲突」列表，用户选择保留本地/远端
```

触发：启动、回前台、写后 5 秒防抖、手动「立即同步」。

## 服务端接口

```
POST /auth/register {email, password}
POST /auth/login    {email, password}
POST /auth/refresh  {refresh_token}
GET  /devices  |  POST /devices {name, platform}  |  DELETE /devices/{id}

POST /sync/push {device_id, changes:[{client_change_id, entity, entity_id, op, base_version, payload, updated_at, deleted_at}]}
  → {accepted:[{entity, entity_id, version}], conflicts:[{entity, entity_id, server_version, server_payload, reason}]}

GET  /sync/pull?since=<version>&limit=200
  → {changes:[{version, entity, entity_id, op, payload, updated_at, deleted_at}], next_version, has_more}

GET  /sync/full?page=0&size=200   → 首次登录全量分页
GET  /sync/state                  → {server_version, record_count}
```

`payload` 是实体 toJson 的 JSON 字符串（与本地 Hive 存的一致），服务端不解析业务字段（只有「完成优先」这一处读取 `isCompleted`）。

## 表

| 表 | 关键列 |
|---|---|
| `users` | id / email / password_hash / created_at |
| `devices` | id / user_id / name / platform / last_seen_at |
| `records` | id / user_id / entity / entity_id / payload / version / updated_at / deleted_at（user+entity+entity_id 唯一） |
| `changes` | id（即 version，全局自增）/ user_id / entity / entity_id / op / payload / updated_at / deleted_at / client_change_id（user+client_change_id 唯一） |
| `user_settings` | user_id / key / value |

生产用 PostgreSQL（`DATABASE_URL=postgresql+asyncpg://...`），本地开发默认 SQLite（`sqlite+aiosqlite:///./dev.db`），无需 Docker。

## 冲突规则

| 场景 | 规则 |
|---|---|
| 一般记录 | 记录级 LWW（`updated_at` 新者胜） |
| 任务完成状态 | **完成优先**：服务端已 `isCompleted=true`，客户端推非完成 → 冲突（`completed-priority`），默认保留服务端 |
| 复盘/规律卡/成果 | 同 id 冲突走 LWW；不同 id 追加 |
| 删除 | `deleted_at` 同步（tombstone），服务端 90 天后物理清理 |
| 学习计划阶段 | `phasesJson` 整体 LWW |
| 备份导入 | 保持「覆盖当前账号本地库」，导入后全部标记待推 |

## 客户端改造点

1. `JsonEntityRepository.put / softDelete` 挂 `onChanged` 回调 → 写 `sync_outbox`（只改这一处）。
2. 本地库按账号分目录：`users/<userId>/`，未登录用 `local/`。
3. 切换账号需重建根（P0 允许「切号后重启应用」，记 pendingUserId；P1 再热切换）。
4. 新增 `SyncController`：token 续期、push/pull 游标、冲突列表、立即同步。
5. 同步设置页：登录/注册、设备名、立即同步、上次同步时间、冲突数、退出登录。

## 明确不做

- CRDT / 实时协同编辑；团队共享空间
- 服务端代跑 AI；同步 AI Key
- 服务端统计计算

## 实施顺序

1. `server/`：FastAPI + 建表 + auth + devices（本批完成）
2. `records/changes` + push（LWW/完成优先/幂等）+ pull/full/state
3. 客户端 `SyncApi` + `sync_outbox`
4. 客户端同步设置页（登录/立即同步/冲突）
5. 首次全量 + 增量游标持久化
6. 冲突列表与「保留本地/远端」
7. 自动同步（启动 / 回前台 / 写后 5s）
8. 端到端联调测试与文档更新