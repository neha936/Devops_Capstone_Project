"""Task Manager API - sample application for the DevOps capstone platform."""
import json
import logging
import os
import sys
import time

from flask import Flask, Response, g, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
DEPLOY_COLOR = os.getenv("DEPLOY_COLOR", "local")
DATA_FILE = os.getenv("DATA_FILE", os.path.join(os.path.dirname(__file__), "..", "sample-data", "tasks.json"))


class JsonFormatter(logging.Formatter):
    """Structured JSON logs so they are easy to search in any log tool."""

    def format(self, record):
        entry = {
            "time": self.formatTime(record, "%Y-%m-%dT%H:%M:%S"),
            "level": record.levelname,
            "message": record.getMessage(),
            "version": APP_VERSION,
            "color": DEPLOY_COLOR,
        }
        entry.update(getattr(record, "extra_fields", {}))
        return json.dumps(entry)


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
logger = logging.getLogger("task-api")
logger.setLevel(logging.INFO)
logger.addHandler(handler)

REQUEST_COUNT = Counter("app_requests_total", "Total HTTP requests", ["method", "endpoint", "status"])
REQUEST_LATENCY = Histogram("app_request_latency_seconds", "Request latency in seconds", ["endpoint"])


def load_tasks():
    try:
        with open(DATA_FILE, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return []


app = Flask(__name__)
tasks = load_tasks()


@app.before_request
def start_timer():
    g.start = time.time()


@app.after_request
def record_metrics(response):
    if request.path != "/metrics":
        duration = time.time() - g.start
        REQUEST_COUNT.labels(request.method, request.path, response.status_code).inc()
        REQUEST_LATENCY.labels(request.path).observe(duration)
        logger.info("request", extra={"extra_fields": {
            "method": request.method,
            "path": request.path,
            "status": response.status_code,
            "duration_ms": round(duration * 1000, 2),
        }})
    return response


@app.route("/")
def index():
    return jsonify(app="Task Manager API", version=APP_VERSION, color=DEPLOY_COLOR)


@app.route("/health")
def health():
    return jsonify(status="healthy")


@app.route("/ready")
def ready():
    return jsonify(status="ready")


@app.route("/api/tasks", methods=["GET"])
def list_tasks():
    return jsonify(tasks)


@app.route("/api/tasks", methods=["POST"])
def create_task():
    data = request.get_json(silent=True) or {}
    title = str(data.get("title", "")).strip()
    if not title:
        return jsonify(error="title is required"), 400
    task = {"id": max((t["id"] for t in tasks), default=0) + 1, "title": title, "done": False}
    tasks.append(task)
    return jsonify(task), 201


@app.route("/api/tasks/<int:task_id>", methods=["GET"])
def get_task(task_id):
    for task in tasks:
        if task["id"] == task_id:
            return jsonify(task)
    return jsonify(error="task not found"), 404


@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


if __name__ == "__main__":
    # Listen on all interfaces so the app is reachable inside a container
    app.run(host="0.0.0.0", port=5000)  # nosec B104
