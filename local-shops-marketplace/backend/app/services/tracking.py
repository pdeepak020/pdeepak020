"""Pickup planning, order tracking and late-shop notices.

Shops pack in parallel while the rider visits them one after another, so the
total pickup time is not the sum of packing times.
"""
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime, timedelta
from itertools import permutations

from sqlalchemy.orm import Session

from app.core.clock import IST, as_utc, now_utc
from app.models import Checkout, MarketplaceOrder, OrderStatus
from app.schemas import TrackingRead, TrackingStopRead
from app.services.geo import Leg, Place, travel_leg
from app.services.notify import notify_shop, notify_user

HANDOVER_MINUTES = 3
_LATE_GRACE = timedelta(minutes=10)
_MAX_EXACT_STOPS = 6
_PREPARING = (OrderStatus.confirmed, OrderStatus.packing)


@dataclass(frozen=True)
class PickupStop:
    key: int
    ready_at: datetime
    place: Place


@dataclass(frozen=True)
class PickupVisit:
    key: int
    leg: Leg | None  # None for the first stop when the rider's position is unknown.
    arrive_at: datetime
    wait_minutes: int
    pickup_at: datetime


@dataclass(frozen=True)
class PickupPlan:
    visits: list[PickupVisit]
    home_leg: Leg
    delivered_at: datetime

    @property
    def all_picked_at(self) -> datetime | None:
        return self.visits[-1].pickup_at if self.visits else None

    @property
    def pickup_minutes(self) -> int:
        """From reaching the first shop until everything is with the rider."""
        if not self.visits:
            return 0
        return _minutes(self.visits[-1].pickup_at - self.visits[0].arrive_at)


def _minutes(value: timedelta) -> int:
    return max(0, -(-int(value.total_seconds()) // 60))


def _follow(
    route: tuple[PickupStop, ...], home: Place, now: datetime, start: Place | None,
    leg_for: Callable[[Place, Place], Leg],
) -> PickupPlan:
    clock, position = now, start
    visits = []
    for stop in route:
        if position is None:
            # Send the rider to arrive just as the first shop finishes.
            leg, arrive = None, max(now, stop.ready_at)
        else:
            leg = leg_for(position, stop.place)
            arrive = clock + timedelta(minutes=leg.minutes)
        begin = max(arrive, stop.ready_at)
        clock = begin + timedelta(minutes=HANDOVER_MINUTES)
        visits.append(PickupVisit(stop.key, leg, arrive, _minutes(begin - arrive), clock))
        position = stop.place
    home_leg = leg_for(position, home) if position is not None else Leg(0, 0)
    return PickupPlan(visits, home_leg, clock + timedelta(minutes=home_leg.minutes))


def plan_pickups(
    stops: list[PickupStop], home: Place, now: datetime, *, start: Place | None = None,
    leg_for: Callable[[Place, Place], Leg] = travel_leg,
) -> PickupPlan:
    """Choose the stop order that reaches the customer first, then the shortest."""
    legs: dict[tuple[Place, Place], Leg] = {}

    def cached_leg(origin: Place, end: Place) -> Leg:
        if (origin, end) not in legs:
            legs[(origin, end)] = leg_for(origin, end)
        return legs[(origin, end)]

    ordered = sorted(stops, key=lambda stop: (stop.ready_at, stop.key))
    routes = permutations(ordered) if len(ordered) <= _MAX_EXACT_STOPS else [tuple(ordered)]
    plans = (_follow(route, home, now, start, cached_leg) for route in routes)
    return min(plans, key=lambda plan: (
        plan.delivered_at,
        plan.home_leg.km + sum(visit.leg.km for visit in plan.visits if visit.leg),
        [visit.key for visit in plan.visits],
    ))


def ready_target(slot: str, prep_minutes: int, now: datetime) -> datetime:
    """When packing should finish: soon for 'asap', else by the slot's start."""
    soonest = now + timedelta(minutes=prep_minutes)
    if slot == "asap":
        return soonest
    begin, end = slot.split("-")
    local = now.astimezone(IST)

    def at(clock: str) -> datetime:
        hour, minute = map(int, clock.split(":"))
        return local.replace(hour=hour, minute=minute, second=0, microsecond=0)

    slot_start = at(begin)
    if soonest >= at(end):
        slot_start += timedelta(days=1)
    return max(soonest, slot_start).astimezone(now.tzinfo)


def start_preparing(checkout: Checkout, now: datetime | None = None) -> None:
    """Start each shop's packing clock once the whole order is confirmed and paid."""
    for order in checkout.orders:
        if order.status in _PREPARING and order.ready_by is None:
            order.ready_by = ready_target(
                checkout.delivery_slot, order.shop.prep_minutes, now or now_utc()
            )


def _event_time(order: MarketplaceOrder, status: OrderStatus) -> datetime | None:
    times = [as_utc(event.created_at) for event in order.events if event.status == status.value]
    return min(times, default=None)


def is_late(order: MarketplaceOrder, now: datetime) -> bool:
    return (
        order.status in _PREPARING
        and order.ready_by is not None
        and as_utc(order.ready_by) + _LATE_GRACE < now
    )


def build_tracking(checkout: Checkout, address, now: datetime | None = None) -> TrackingRead:
    now = now or now_utc()
    home = Place(
        address.latitude if address else None, address.longitude if address else None
    )
    orders = [order for order in checkout.orders if order.status != OrderStatus.cancelled]
    picked_at = {order.id: _event_time(order, OrderStatus.picked_up) for order in orders}
    delivered = [_event_time(order, OrderStatus.delivered) for order in orders]
    finished = bool(orders) and all(delivered)

    def place(order: MarketplaceOrder) -> Place:
        return Place(order.shop.latitude, order.shop.longitude, order.shop.distance_km)

    def ready_estimate(order: MarketplaceOrder) -> datetime:
        actual = _event_time(order, OrderStatus.ready)
        if actual:
            return actual
        if order.ready_by is None:
            return ready_target(checkout.delivery_slot, order.shop.prep_minutes, now)
        planned = as_utc(order.ready_by)
        # A shop past its time is assumed to need five more minutes.
        return planned if planned > now else now + timedelta(minutes=5)

    waiting = [order for order in orders if picked_at[order.id] is None and order.status not in {
        OrderStatus.picked_up, OrderStatus.delivered,
    }]
    collected = sorted(
        (order for order in orders if picked_at[order.id]), key=lambda order: picked_at[order.id]
    )
    active = bool(orders) and not finished
    plan = plan_pickups(
        [PickupStop(order.id, ready_estimate(order), place(order)) for order in waiting],
        home, now, start=place(collected[-1]) if collected else None,
    ) if active else None

    by_id = {order.id: order for order in orders}
    stops, previous = [], None
    for order in collected:
        leg = travel_leg(place(previous), place(order)) if previous else None
        stops.append(_stop_read(order, leg, picked_up_at=picked_at[order.id], now=now))
        previous = order
    for visit in plan.visits if plan else []:
        stops.append(_stop_read(by_id[visit.key], visit.leg, visit=visit, now=now,
                                ready_estimate=ready_estimate(by_id[visit.key])))
    home_leg = plan.home_leg if plan else (
        travel_leg(place(collected[-1]), home) if collected else Leg(0, 0)
    )
    first = stops[0] if stops else None
    last_pick = max(
        (stop.picked_up_at or stop.pickup_estimate for stop in stops
         if stop.picked_up_at or stop.pickup_estimate), default=None,
    )
    first_reach = first and (first.picked_up_at or first.rider_arrives_at)
    rider = next((order.rider for order in orders if order.rider), None)
    return TrackingRead(
        checkout_id=checkout.id,
        status=checkout.status,
        is_waiting_for_shops=checkout.status in {"pending_confirmation", "awaiting_payment"},
        is_delayed=any(is_late(order, now) for order in orders),
        rider_name=rider.full_name if rider and active else None,
        stops=stops,
        home_leg_km=home_leg.km,
        home_leg_minutes=home_leg.minutes,
        total_km=round(home_leg.km + sum(stop.leg_km or 0 for stop in stops), 2),
        total_pickup_minutes=(
            _minutes(last_pick - first_reach) if last_pick and first_reach else 0
        ),
        all_picked_at=last_pick,
        delivery_eta=plan.delivered_at if plan else None,
        delivered_at=max(delivered) if finished else None,
    )


def _stop_read(
    order: MarketplaceOrder, leg: Leg | None, *, now: datetime, visit: PickupVisit | None = None,
    picked_up_at: datetime | None = None, ready_estimate: datetime | None = None,
) -> TrackingStopRead:
    ready_at = _event_time(order, OrderStatus.ready)
    return TrackingStopRead(
        order_id=order.id,
        shop_name=order.shop.name,
        shop_address=order.shop.address,
        status=order.status.value,
        is_late=is_late(order, now),
        leg_km=leg.km if leg else None,
        leg_minutes=leg.minutes if leg else None,
        confirmed_at=_event_time(order, OrderStatus.confirmed),
        ready_at=ready_at,
        ready_estimate=None if ready_at else ready_estimate,
        rider_arrives_at=visit.arrive_at if visit else None,
        wait_minutes=visit.wait_minutes if visit else 0,
        pickup_estimate=visit.pickup_at if visit else None,
        picked_up_at=picked_up_at,
    )


def notify_late_orders(db: Session, now: datetime | None = None) -> int:
    """Tell the customer and shop once when packing runs late."""
    now = now or now_utc()
    orders = (
        db.query(MarketplaceOrder)
        .filter(
            MarketplaceOrder.status.in_(_PREPARING),
            MarketplaceOrder.ready_by < now - _LATE_GRACE,
            MarketplaceOrder.delay_notified_at.is_(None),
        )
        .with_for_update(skip_locked=True)
        .all()
    )
    for order in orders:
        order.delay_notified_at = now
        notify_user(
            db, order.customer_id, "Order running late",
            f"{order.shop.name} needs more time to pack. Your delivery time was updated.",
        )
        notify_shop(
            db, order.shop, "Order is late",
            f"Order #{order.id} should have been packed by now. Please finish packing it.",
        )
    db.commit()
    return len(orders)
