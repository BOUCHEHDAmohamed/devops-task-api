import json
import logging

import pytest
from fastapi.testclient import TestClient

from app import main
from app.main import app

client = TestClient(app)


@pytest.fixture(autouse=True)
def reset_store():
    main._tasks.clear()
    main._next_id = 1
    yield


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_create_and_get_task():
    r = client.post("/tasks", json={"title": "Write Dockerfile"})
    assert r.status_code == 201
    task = r.json()
    assert task == {"id": 1, "title": "Write Dockerfile", "done": False}
    assert client.get("/tasks/1").json() == task


def test_list_tasks():
    client.post("/tasks", json={"title": "a"})
    client.post("/tasks", json={"title": "b"})
    assert len(client.get("/tasks").json()) == 2


def test_update_task():
    client.post("/tasks", json={"title": "a"})
    r = client.put("/tasks/1", json={"title": "a", "done": True})
    assert r.status_code == 200
    assert r.json()["done"] is True


def test_delete_task():
    client.post("/tasks", json={"title": "a"})
    assert client.delete("/tasks/1").status_code == 204
    assert client.get("/tasks/1").status_code == 404


@pytest.mark.parametrize("method", ["get", "delete"])
def test_missing_task_returns_404(method):
    assert getattr(client, method)("/tasks/999").status_code == 404


def test_update_missing_task_returns_404():
    assert client.put("/tasks/999", json={"title": "x"}).status_code == 404


def test_validation_rejects_empty_title():
    assert client.post("/tasks", json={"title": ""}).status_code == 422


def test_metrics_endpoint_counts_requests():
    client.get("/tasks")
    body = client.get("/metrics").text
    assert "http_requests_total" in body
    assert 'path="/tasks"' in body
    assert "http_request_duration_seconds_bucket" in body


def test_trace_id_header_present():
    r = client.get("/tasks")
    assert len(r.headers.get("X-Trace-Id", "")) == 32


def test_logs_are_structured_json():
    record = logging.LogRecord("t", logging.INFO, __file__, 1, "hello", None, None)
    record.extra_fields = {"path": "/tasks"}
    entry = json.loads(main.JsonFormatter().format(record))
    assert entry["msg"] == "hello"
    assert entry["path"] == "/tasks"
    assert entry["level"] == "INFO"


def test_security_headers_present():
    r = client.get("/health")
    assert r.headers["X-Content-Type-Options"] == "nosniff"
    assert r.headers["Cross-Origin-Resource-Policy"] == "same-origin"
