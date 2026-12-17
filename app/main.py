"""Task API (Mohamed Bouchehda): CRUD tasks + Prometheus metrics, JSON logs, OTel tracing."""
import json
import logging
import os
import sys
import time
from datetime import UTC, datetime
from threading import Lock

from fastapi import FastAPI, HTTPException, Request, Response
from opentelemetry import trace
from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest
from pydantic import BaseModel, Field

SERVICE_NAME = os.getenv("SERVICE_NAME", "task-api")
VERSION = os.getenv("APP_VERSION", "1.0.0")
HEADERS = {"X-Content-Type-Options": "nosniff", "Cross-Origin-Resource-Policy": "same-origin"}

# ---------- Logs: one JSON object per line, with the trace id attached ----------
class JsonFormatter(logging.Formatter):
    def format(self, record):
        span_ctx = trace.get_current_span().get_span_context()
        entry = {
            "ts": datetime.now(UTC).isoformat(),
            "level": record.levelname,
            "service": SERVICE_NAME,
            "msg": record.getMessage(),
            "trace_id": format(span_ctx.trace_id, "032x") if span_ctx.is_valid else None,
        }
        entry.update(getattr(record, "extra_fields", {}))
        return json.dumps(entry)


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
log = logging.getLogger(SERVICE_NAME)
log.handlers = [handler]
log.setLevel(os.getenv("LOG_LEVEL", "INFO"))
log.propagate = False

# ---------- Tracing: OpenTelemetry, exported over OTLP when an endpoint is set ----------
provider = TracerProvider(resource=Resource.create({"service.name": SERVICE_NAME}))
if os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT"):
    from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter

    provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter()))
trace.set_tracer_provider(provider)
tracer = trace.get_tracer(SERVICE_NAME)

# ---------- Metrics: request count, latency, number of tasks ----------
REQUESTS = Counter("http_requests_total", "Total HTTP requests", ["method", "path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "Request latency", ["method", "path"])
TASKS = Gauge("tasks_total", "Number of tasks currently stored")

app = FastAPI(title="Task API", version=VERSION)
FastAPIInstrumentor.instrument_app(app, excluded_urls="metrics,health")


class TaskIn(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    done: bool = False


class Task(TaskIn):
    id: int


_tasks: dict[int, Task] = {}
_next_id, _lock = 1, Lock()


@app.middleware("http")
async def observe(request: Request, call_next):
    start = time.perf_counter()
    try:
        response = await call_next(request)
    except Exception:
        log.exception("unhandled error", extra={"extra_fields": {"path": request.url.path}})
        response = Response("Internal Server Error", status_code=500)
    elapsed = time.perf_counter() - start
    path = getattr(request.scope.get("route"), "path", "unmatched")  # route template
    REQUESTS.labels(request.method, path, response.status_code).inc()
    LATENCY.labels(request.method, path).observe(elapsed)
    span_ctx = trace.get_current_span().get_span_context()
    if span_ctx.is_valid:
        response.headers["X-Trace-Id"] = format(span_ctx.trace_id, "032x")
    response.headers.update(HEADERS)
    if path not in ("/metrics", "/health"):
        fields = {"method": request.method, "path": request.url.path,
                  "status": response.status_code, "duration_ms": round(elapsed * 1000, 2)}
        level = logging.ERROR if response.status_code >= 500 else logging.INFO
        log.log(level, "request", extra={"extra_fields": fields})
    return response


@app.get("/health")
def health():
    return {"status": "ok", "version": VERSION}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.get("/tasks", response_model=list[Task])
def list_tasks():
    return list(_tasks.values())


@app.post("/tasks", response_model=Task, status_code=201)
def create_task(body: TaskIn):
    global _next_id
    with tracer.start_as_current_span("store.create"), _lock:
        task = Task(id=_next_id, **body.model_dump())
        _tasks[task.id] = task
        _next_id += 1
        TASKS.set(len(_tasks))
    return task


@app.get("/tasks/{task_id}", response_model=Task)
def get_task(task_id: int):
    if task_id not in _tasks:
        log.warning("task not found", extra={"extra_fields": {"task_id": task_id}})
        raise HTTPException(status_code=404, detail="Task not found")
    return _tasks[task_id]


@app.put("/tasks/{task_id}", response_model=Task)
def update_task(task_id: int, body: TaskIn):
    with tracer.start_as_current_span("store.update"), _lock:
        if task_id not in _tasks:
            raise HTTPException(status_code=404, detail="Task not found")
        _tasks[task_id] = Task(id=task_id, **body.model_dump())
    return _tasks[task_id]


@app.delete("/tasks/{task_id}", status_code=204)
def delete_task(task_id: int):
    with tracer.start_as_current_span("store.delete"), _lock:
        if _tasks.pop(task_id, None) is None:
            raise HTTPException(status_code=404, detail="Task not found")
        TASKS.set(len(_tasks))
    return Response(status_code=204)
