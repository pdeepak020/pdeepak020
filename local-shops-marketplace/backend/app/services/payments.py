import uuid
from dataclasses import dataclass

from app.core.config import settings
from app.models import Checkout


@dataclass(frozen=True)
class PaymentReceipt:
    provider: str
    status: str
    transaction_ref: str


class PaymentUnavailable(Exception):
    pass


class DevelopmentPaymentGateway:
    def record_payment(self, checkout: Checkout) -> PaymentReceipt:
        return PaymentReceipt(
            provider="dev",
            status="recorded",
            transaction_ref=f"DEV-{uuid.uuid4().hex[:16].upper()}",
        )


class RazorpayPaymentGateway:
    def record_payment(self, checkout: Checkout) -> PaymentReceipt:
        raise PaymentUnavailable(
            "Razorpay credentials are not configured. No payment was attempted."
        )


def payment_gateway() -> DevelopmentPaymentGateway | RazorpayPaymentGateway:
    if settings.is_development:
        return DevelopmentPaymentGateway()
    return RazorpayPaymentGateway()
