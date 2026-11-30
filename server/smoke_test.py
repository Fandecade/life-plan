"""同步服务端 P0 端到端自测：注册 → 设备 → push（幂等/完成优先）→ pull/full/state。"""

import json
import os
import urllib.error
import urllib.request

BASE = os.environ.get("BASE", "http://127.0.0.1:8787")


def call(method, path, body=None, token=None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    request = urllib.request.Request(BASE + path, data=data, method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(request) as response:
            return response.status, json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read().decode("utf-8"))


def main() -> None:
    email = "smoke-%d@example.com" % os.getpid()
    status, body = call(
        "POST", "/auth/register", {"email": email, "password": "123456"}
    )
    assert status == 200, body
    token = body["access_token"]
    assert body["refresh_token"]

    status, body = call(
        "POST", "/devices", {"name": "smoke", "platform": "macos"}, token
    )
    assert status == 200, body
    device_id = body["id"]

    status, body = call("POST", "/auth/login", {"email": email, "password": "123456"})
    assert status == 200, body

    change = {
        "client_change_id": "c1",
        "entity": "action_items",
        "entity_id": "t1",
        "op": "insert",
        "payload": json.dumps(
            {"title": "写复盘", "isCompleted": False}, ensure_ascii=False
        ),
        "updated_at": "2026-11-29T10:00:00Z",
    }
    status, body = call(
        "POST", "/sync/push", {"device_id": device_id, "schema_version": 2, "changes": [change]}, token
    )
    assert status == 200 and body["accepted"], body
    version = body["accepted"][0]["version"]

    status, body = call(
        "POST", "/sync/push", {"device_id": device_id, "schema_version": 2, "changes": [change]}, token
    )
    assert status == 200 and body["accepted"][0]["version"] == version, body

    done = dict(
        change,
        client_change_id="c2",
        payload=json.dumps(
            {"title": "写复盘", "isCompleted": True}, ensure_ascii=False
        ),
        updated_at="2026-11-29T11:00:00Z",
    )
    status, body = call(
        "POST", "/sync/push", {"device_id": device_id, "schema_version": 2, "changes": [done]}, token
    )
    assert status == 200 and body["accepted"], body

    revert = dict(
        change,
        client_change_id="c3",
        payload=json.dumps(
            {"title": "写复盘", "isCompleted": False}, ensure_ascii=False
        ),
        updated_at="2026-11-29T12:00:00Z",
    )
    status, body = call(
        "POST", "/sync/push", {"device_id": device_id, "schema_version": 2, "changes": [revert]}, token
    )
    assert status == 200, body
    assert body["conflicts"], body
    assert body["conflicts"][0]["reason"] == "completed-priority", body

    status, body = call("GET", "/sync/pull?since=0&limit=200", token=token)
    assert status == 200 and len(body["changes"]) >= 2, body
    assert body["next_version"] >= version, body

    status, body = call("GET", "/sync/full?page=0&size=200", token=token)
    assert status == 200 and len(body["records"]) == 1, body
    assert json.loads(body["records"][0]["payload"])["isCompleted"] is True, body

    status, body = call("GET", "/sync/state", token=token)
    assert status == 200 and body["record_count"] == 1, body

    status, unauthorized = call("GET", "/sync/state")
    assert status == 401, (status, unauthorized)

    print("SMOKE OK version=%s" % version)


if __name__ == "__main__":
    main()