"""Time helpers. Rows are stored in UTC; shop days and slots follow India time."""
from datetime import datetime, timedelta, timezone

IST = timezone(timedelta(hours=5, minutes=30))


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


def as_utc(value: datetime) -> datetime:
    """SQLite returns naive datetimes; treat those as the UTC they were saved in."""
    return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value


def local_day_start(now: datetime | None = None) -> datetime:
    local = (now or now_utc()).astimezone(IST)
    return local.replace(hour=0, minute=0, second=0, microsecond=0).astimezone(timezone.utc)


def local_date(value: datetime) -> str:
    return as_utc(value).astimezone(IST).date().isoformat()
