import os
import sys

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from app import app  # noqa: E402


@pytest.fixture
def client():
    app.config["TESTING"] = True
    with app.test_client() as c:
        yield c


def test_index(client):
    res = client.get("/")
    assert res.status_code == 200
    assert res.get_json()["app"] == "Task Manager API"


def test_health_and_ready(client):
    assert client.get("/health").get_json()["status"] == "healthy"
    assert client.get("/ready").get_json()["status"] == "ready"


def test_list_tasks_loads_sample_data(client):
    res = client.get("/api/tasks")
    assert res.status_code == 200
    assert len(res.get_json()) >= 3


def test_create_and_get_task(client):
    res = client.post("/api/tasks", json={"title": "Write report"})
    assert res.status_code == 201
    task_id = res.get_json()["id"]
    assert client.get(f"/api/tasks/{task_id}").get_json()["title"] == "Write report"


def test_create_task_validation(client):
    assert client.post("/api/tasks", json={}).status_code == 400


def test_task_not_found(client):
    assert client.get("/api/tasks/9999").status_code == 404


def test_metrics_endpoint(client):
    client.get("/health")
    res = client.get("/metrics")
    assert res.status_code == 200
    assert b"app_requests_total" in res.data
