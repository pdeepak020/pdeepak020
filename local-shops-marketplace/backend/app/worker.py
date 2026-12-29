"""Small background loop for late-order notices and phone push."""
import asyncio
import logging
from contextlib import asynccontextmanager, suppress

from fastapi import FastAPI
from fastapi.concurrency import run_in_threadpool

from app.core.config import settings
from app.db.session import SessionLocal
from app.services.push import send_pending_push
from app.services.tracking import notify_late_orders

logger = logging.getLogger(__name__)


def run_maintenance() -> None:
    for task in (notify_late_orders, send_pending_push):
        try:
            with SessionLocal() as db:
                task(db)
        except Exception:  # One failed round must not stop later rounds.
            logger.exception("Background task %s failed", task.__name__)


async def _loop() -> None:
    while True:
        await run_in_threadpool(run_maintenance)
        await asyncio.sleep(settings.maintenance_interval_seconds)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    if settings.app_env == "test":
        yield
        return
    task = asyncio.create_task(_loop())
    yield
    task.cancel()
    with suppress(asyncio.CancelledError):
        await task
