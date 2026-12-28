from app.models import Coupon


CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE = 1000
SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE = 500


def coupon_discount_paise(coupon: Coupon, subtotal_paise: int) -> int:
    if subtotal_paise < coupon.minimum_subtotal_paise:
        return 0
    return min(
        subtotal_paise * coupon.discount_percent // 100,
        coupon.max_discount_paise,
    )


def allocate_paise(total_paise: int, weights: list[int]) -> list[int]:
    """Allocate integer paise proportionally, assigning remainders deterministically."""
    if total_paise < 0 or any(weight < 0 for weight in weights):
        raise ValueError("Amounts and weights must be non-negative.")
    if not weights:
        if total_paise:
            raise ValueError("Cannot allocate an amount without recipients.")
        return []
    weight_total = sum(weights)
    if weight_total == 0:
        if total_paise:
            raise ValueError("Cannot allocate an amount across zero weights.")
        return [0] * len(weights)

    shares = [(total_paise * weight) // weight_total for weight in weights]
    remainders = [(total_paise * weight) % weight_total for weight in weights]
    remaining = total_paise - sum(shares)
    for index in sorted(range(len(weights)), key=lambda i: (-remainders[i], i))[:remaining]:
        shares[index] += 1
    return shares
