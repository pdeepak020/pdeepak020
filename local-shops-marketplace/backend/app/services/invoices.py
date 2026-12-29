"""Printable shop bills. Prices include GST, so tax is worked out from each line total."""
from html import escape

from sqlalchemy.orm import Session

from app.core.clock import IST, as_utc, now_utc
from app.models import MarketplaceOrder, Shop
from app.services.brands import full_name


def split_gst(total_paise: int, gst_percent: int) -> tuple[int, int, int]:
    """Return taxable value, CGST and SGST that add up exactly to the total."""
    taxable = (total_paise * 100 * 2 + 100 + gst_percent) // (2 * (100 + gst_percent))
    tax = total_paise - taxable
    return taxable, tax // 2, tax - tax // 2


def ensure_invoice_number(db: Session, order: MarketplaceOrder) -> None:
    """Give the bill the shop's next number, restarting each financial year."""
    if order.invoice_number:
        return
    shop = db.query(Shop).filter(
        Shop.id == order.shop_id
    ).with_for_update().populate_existing().one()
    db.refresh(order, ["invoice_number"])
    if order.invoice_number:
        return
    now = now_utc()
    local = now.astimezone(IST)
    first_year = local.year if local.month >= 4 else local.year - 1
    prefix = f"{shop.id}/{first_year % 100:02d}-{(first_year + 1) % 100:02d}/"
    started = db.query(MarketplaceOrder.id).filter(
        MarketplaceOrder.shop_id == shop.id, MarketplaceOrder.invoice_number.like(f"{prefix}%")
    ).first()
    shop.invoice_counter = shop.invoice_counter + 1 if started else 1
    order.invoice_number = f"{prefix}{shop.invoice_counter:04d}"
    order.invoiced_at = now


def _money(paise: int) -> str:
    return f"₹{paise // 100:,}.{paise % 100:02d}"


def render_invoice(order: MarketplaceOrder) -> str:
    shop, checkout, customer = order.shop, order.checkout, order.customer
    registered = bool(shop.gstin)
    rows, taxable_total, cgst_total, sgst_total = [], 0, 0, 0
    for item in order.items:
        total = round(item.quantity * item.unit_price_paise)
        taxable, cgst, sgst = split_gst(total, item.gst_percent if registered else 0)
        taxable_total, cgst_total, sgst_total = (
            taxable_total + taxable, cgst_total + cgst, sgst_total + sgst
        )
        tax = (
            f"<td>{item.gst_percent}%</td><td>{_money(taxable)}</td>"
            f"<td>{_money(cgst)}</td><td>{_money(sgst)}</td>" if registered else ""
        )
        rows.append(
            f"<tr><td class=l>{escape(full_name(item.brand, item.product_name))}</td>"
            f"<td>{item.quantity:g} {escape(item.unit)}</td>"
            f"<td>{_money(item.unit_price_paise)}</td>{tax}<td>{_money(total)}</td></tr>"
        )
    tax_head = "<th>GST</th><th>Taxable</th><th>CGST</th><th>SGST</th>" if registered else ""
    tax_total = (
        f"<tr><td class=l>Taxable value</td><td>{_money(taxable_total)}</td></tr>"
        f"<tr><td class=l>CGST</td><td>{_money(cgst_total)}</td></tr>"
        f"<tr><td class=l>SGST</td><td>{_money(sgst_total)}</td></tr>" if registered else ""
    )
    discount = (
        f"<tr><td class=l>Marketplace coupon</td><td>-{_money(order.discount_paise)}</td></tr>"
        if order.discount_paise else ""
    )
    buyer = escape(customer.business_name or customer.full_name or "Customer")
    buyer_gstin = f"<br>GSTIN: {escape(customer.gstin)}" if customer.gstin else ""
    date = as_utc(order.invoiced_at).astimezone(IST).strftime("%d %b %Y")
    title = "Tax Invoice" if registered else "Bill"
    sample = (
        "<p class=sample>SAMPLE - not a real bill</p>" if shop.is_sample or order.is_sample else ""
    )
    return f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} {escape(order.invoice_number)}</title>
<style>
body{{font:15px/1.45 system-ui,sans-serif;max-width:800px;margin:24px auto;padding:0 16px;color:#17211b}}
table{{width:100%;border-collapse:collapse;margin:14px 0}} .wide{{overflow-x:auto}}
th,td{{border-bottom:1px solid #d5ddd7;padding:7px 5px;text-align:right}} th.l,td.l{{text-align:left}}
.top{{display:flex;gap:24px;flex-wrap:wrap;justify-content:space-between}} .sum{{max-width:340px;margin-left:auto}}
.sum tr:last-child{{font-weight:700}} .sample{{color:#9b2c00;font-weight:700}} small{{color:#4b5a51}}
button{{font:inherit;padding:12px 20px;border:0;border-radius:10px;background:#176b45;color:#fff}}
@media print{{button{{display:none}}}}
</style></head><body>
<button onclick="print()">Print or save as PDF</button>{sample}
<h1>{title}</h1>
<div class=top><div><strong>{escape(shop.name)}</strong><br>{escape(shop.address)}
{f"<br>GSTIN: {escape(shop.gstin)}" if registered else ""}</div>
<div>Bill no: {escape(order.invoice_number)}<br>Date: {date}<br>Order: #{checkout.id}</div>
<div><strong>Bill to</strong><br>{buyer}{buyer_gstin}<br>{escape(checkout.address_line)}<br>{escape(checkout.address_area)}</div></div>
<div class=wide><table><tr><th class=l>Item</th><th>Qty</th><th>Price</th>{tax_head}<th>Total</th></tr>{"".join(rows)}</table></div>
<table class=sum>{tax_total}
<tr><td class=l>Shop bill total</td><td>{_money(order.subtotal_paise)}</td></tr></table>
<h3>How you paid</h3>
<table class=sum><tr><td class=l>Shop bill</td><td>{_money(order.subtotal_paise)}</td></tr>{discount}
<tr><td class=l>Delivery fee</td><td>{_money(order.delivery_fee_paise)}</td></tr>
<tr><td class=l>Total paid</td><td>{_money(order.total_paise)}</td></tr></table>
<small>Item prices include GST. The coupon and delivery fee belong to the marketplace and are not part of the shop's bill.</small>
</body></html>"""
