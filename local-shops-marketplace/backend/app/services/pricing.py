from app.models import Product

SHOP_COMMISSION_BASIS_POINTS = 500


def unit_price_paise(product: Product, quantity: float) -> int:
    """The wholesale price applies once the quantity reaches the shop's minimum."""
    if (
        product.bulk_min_quantity is not None
        and product.bulk_price_paise is not None
        and quantity >= product.bulk_min_quantity
    ):
        return min(product.bulk_price_paise, product.price_paise)
    return product.price_paise


def commission_paise(subtotal_paise: int) -> int:
    return (subtotal_paise * SHOP_COMMISSION_BASIS_POINTS + 5000) // 10000
