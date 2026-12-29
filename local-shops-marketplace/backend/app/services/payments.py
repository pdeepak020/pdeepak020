import hashlib
import hmac
import uuid
from dataclasses import dataclass

import httpx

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
    provider = "dev"

    def record_payment(self, checkout: Checkout) -> PaymentReceipt:
        return PaymentReceipt(
            provider="dev",
            status="recorded",
            transaction_ref=f"DEV-{uuid.uuid4().hex[:16].upper()}",
        )


class RazorpayPaymentGateway:
    """Create an order, let Razorpay Checkout collect money, then verify its signature."""
    provider = "razorpay"

    def record_payment(self, checkout: Checkout) -> PaymentReceipt:
        raise PaymentUnavailable(
            "Online payment is not available here yet. No payment was attempted."
        )

    def _post(self, path: str, body: dict, idempotency_key: str | None = None) -> dict:
        if not (settings.razorpay_key_id and settings.razorpay_key_secret):
            raise PaymentUnavailable(
                "Razorpay credentials are not configured. No payment was attempted."
            )
        headers = {"X-Refund-Idempotency": idempotency_key} if idempotency_key else {}
        try:
            response = httpx.post(
                f"https://api.razorpay.com/v1/{path}",
                auth=(settings.razorpay_key_id, settings.razorpay_key_secret),
                json=body, headers=headers, timeout=15,
            )
            response.raise_for_status()
            return response.json()
        except (httpx.HTTPError, ValueError) as error:
            raise PaymentUnavailable("The payment service did not respond. Try again.") from error

    def create_order(self, checkout: Checkout) -> str:
        return self._post("orders", {
            "amount": checkout.total_paise, "currency": "INR",
            "receipt": f"checkout-{checkout.id}",
        })["id"]

    def refund(self, payment_id: str, amount_paise: int, key: str) -> None:
        self._post(f"payments/{payment_id}/refund", {"amount": amount_paise}, key)


def _signature_matches(secret: str, message: bytes, signature: str) -> bool:
    if not secret:
        return False
    expected = hmac.new(secret.encode(), message, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected.encode(), signature.encode())


def payment_signature_is_valid(order_id: str, payment_id: str, signature: str) -> bool:
    return _signature_matches(
        settings.razorpay_key_secret, f"{order_id}|{payment_id}".encode(), signature
    )


def webhook_signature_is_valid(body: bytes, signature: str) -> bool:
    return _signature_matches(settings.razorpay_webhook_secret, body, signature)


def payment_gateway() -> DevelopmentPaymentGateway | RazorpayPaymentGateway:
    if settings.is_development and settings.payment_provider == "dev":
        return DevelopmentPaymentGateway()
    return RazorpayPaymentGateway()
