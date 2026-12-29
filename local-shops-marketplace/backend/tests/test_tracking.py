from datetime import datetime, timedelta, timezone

import pytest

from app.services.geo import Leg, Place, estimate_leg, haversine_km
from app.services.tracking import PickupStop, plan_pickups, ready_target

NOW = datetime(2026, 1, 5, 6, 0, tzinfo=timezone.utc)  # 11:30 in India
HOME = Place()
A, B, C = Place(home_km=1), Place(home_km=2), Place(home_km=3)


def _at(minutes):
    return NOW + timedelta(minutes=minutes)


def _five_minutes(_start, _end):
    return Leg(1.0, 5)


def test_shops_pack_in_parallel_and_rider_collects_in_sequence():
    plan = plan_pickups(
        [PickupStop(1, _at(10), A), PickupStop(2, _at(30), B)], HOME, NOW, leg_for=_five_minutes
    )
    first, second = plan.visits
    assert (first.key, first.arrive_at, first.pickup_at) == (1, _at(10), _at(13))
    # Reaches shop B at 18, waits 12 minutes for packing, leaves at 33.
    assert (second.arrive_at, second.wait_minutes, second.pickup_at) == (_at(18), 12, _at(33))
    assert plan.pickup_minutes == 23
    assert plan.delivered_at == _at(38)


def test_no_waiting_when_second_shop_is_already_packed():
    plan = plan_pickups(
        [PickupStop(1, _at(10), A), PickupStop(2, _at(12), B)], HOME, NOW, leg_for=_five_minutes
    )
    assert [visit.wait_minutes for visit in plan.visits] == [0, 0]
    assert plan.delivered_at == _at(10 + 3 + 5 + 3 + 5)


def test_route_avoids_doubling_back_and_continues_from_last_pickup():
    stops = [PickupStop(1, NOW, A), PickupStop(2, NOW, B), PickupStop(3, NOW, C)]
    assert [visit.key for visit in plan_pickups(stops, HOME, NOW, leg_for=estimate_leg).visits] == [3, 2, 1]
    resumed = plan_pickups([PickupStop(2, _at(1), B)], HOME, NOW, start=C, leg_for=estimate_leg)
    assert resumed.visits[0].leg == Leg(1, 4)
    assert resumed.visits[0].arrive_at == _at(4)
    assert plan_pickups([], HOME, NOW, start=B, leg_for=estimate_leg).delivered_at == _at(8)


def test_ready_time_follows_slot_in_india_time():
    assert ready_target("asap", 15, NOW) == _at(15)
    assert ready_target("10:00-12:00", 15, NOW) == _at(15)
    assert ready_target("16:00-18:00", 15, NOW) == _at(270)
    assert ready_target("10:00-12:00", 45, NOW) == _at(-90 + 24 * 60)


def test_haversine_distance():
    assert haversine_km(28.0, 77.0, 29.0, 77.0) == pytest.approx(111.2, abs=0.1)
    assert haversine_km(28.0, 77.0, 28.0, 77.0) == 0
