"""Distance and travel time: Google Routes when a key is set, otherwise an estimate."""
import logging
import math
from dataclasses import dataclass

import httpx

from app.core.config import settings

logger = logging.getLogger(__name__)

_ROAD_FACTOR = 1.3  # Streets are longer than a straight line.
_MINUTES_PER_KM = 4  # About 15 km/h through a residential sector.
_CACHE_SECONDS = 600


@dataclass(frozen=True)
class Place:
    """A point; `home_km` is used when coordinates are missing."""
    latitude: float | None = None
    longitude: float | None = None
    home_km: float = 0.0

    @property
    def has_coordinates(self) -> bool:
        return self.latitude is not None and self.longitude is not None


@dataclass(frozen=True)
class Leg:
    km: float
    minutes: int


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    lat_a, lat_b = math.radians(lat1), math.radians(lat2)
    step = (
        math.sin((lat_b - lat_a) / 2) ** 2
        + math.cos(lat_a) * math.cos(lat_b) * math.sin(math.radians(lng2 - lng1) / 2) ** 2
    )
    return 2 * 6371.0 * math.asin(math.sqrt(step))


def estimate_leg(start: Place, end: Place) -> Leg:
    if start.has_coordinates and end.has_coordinates:
        km = _ROAD_FACTOR * haversine_km(
            start.latitude, start.longitude, end.latitude, end.longitude
        )
    else:
        # Only distances from home are known, so this is the least they can be apart.
        km = max(0.3, abs(start.home_km - end.home_km))
    return Leg(km=round(km, 2), minutes=max(1, math.ceil(km * _MINUTES_PER_KM)))


_memory_cache: dict[str, str] = {}


def _cache():
    import redis

    return redis.Redis.from_url(
        settings.redis_url, socket_connect_timeout=0.3, socket_timeout=0.3, decode_responses=True
    )


def _cache_get(key: str) -> str | None:
    try:
        return _cache().get(key)
    except Exception:  # Redis is optional: fall back to this process's memory.
        return _memory_cache.get(key)


def _cache_set(key: str, value: str) -> None:
    try:
        _cache().setex(key, _CACHE_SECONDS, value)
    except Exception:
        if len(_memory_cache) > 2000:
            _memory_cache.clear()
        _memory_cache[key] = value


def _google_leg(start: Place, end: Place) -> Leg:
    key = "route:" + ":".join(
        f"{value:.4f}" for value in (start.latitude, start.longitude, end.latitude, end.longitude)
    )
    cached = _cache_get(key)
    if cached:
        km, minutes = cached.split("|")
        return Leg(float(km), int(minutes))

    def point(place: Place) -> dict:
        return {"location": {"latLng": {
            "latitude": place.latitude, "longitude": place.longitude,
        }}}

    response = httpx.post(
        "https://routes.googleapis.com/directions/v2:computeRoutes",
        headers={
            "X-Goog-Api-Key": settings.google_maps_api_key,
            "X-Goog-FieldMask": "routes.distanceMeters,routes.duration",
        },
        json={"origin": point(start), "destination": point(end), "travelMode": "TWO_WHEELER"},
        timeout=4,
    )
    response.raise_for_status()
    route = response.json()["routes"][0]
    seconds = float(route["duration"].rstrip("s"))
    leg = Leg(
        km=round(route.get("distanceMeters", 0) / 1000, 2),
        minutes=max(1, math.ceil(seconds / 60)),
    )
    _cache_set(key, f"{leg.km}|{leg.minutes}")
    return leg


def travel_leg(start: Place, end: Place) -> Leg:
    if settings.google_maps_api_key and start.has_coordinates and end.has_coordinates:
        try:
            return _google_leg(start, end)
        except (httpx.HTTPError, KeyError, IndexError, ValueError) as error:
            logger.warning("Google Routes failed, using an estimate: %s", type(error).__name__)
    return estimate_leg(start, end)
