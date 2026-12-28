# Local Shops Marketplace — Phase 5

Flutter customer and shopkeeper app plus the backend for the Delta 1, Greater Noida marketplace. Customers can browse shops/products, maintain a persistent cart and saved lists, build typed/photo/voice shopping lists, compare shops, split checkout, select delivery slots and track orders. Shopkeepers can review live orders, manage stock and shop details, follow missed demand, place supplier restock orders, manage staff and review estimated earnings.

## Folder structure

```text
local-shops-marketplace/
  customer_app/
    lib/           # Flutter screens, navigation, state, OCR and API client
    android/
    ios/
    test/
  backend/
    app/
      api/       # versioned HTTP routes and auth dependencies
      core/      # settings and JWT/OTP security
      db/        # SQLAlchemy base and sessions
      models.py  # relational schema
      schemas.py # validated API request/response shapes
      seed.py    # idempotent sample data and sample-only reset
    alembic/versions/ # schema migrations
    tests/       # API and auth tests
    Dockerfile
    requirements.txt
    .env.example
  docker-compose.yml
  README.md
```

## Database schema

| Table | Purpose / important relationships |
|---|---|
| `users` | Unique phone, display name, Customer/Shopkeeper/Admin/Rider role |
| `otp_challenges` | Hashed one-time code, expiry, attempt count and consumed state |
| `addresses` | Customer addresses and optional coordinates |
| `shops` | Owner, category, Delta 1 location, distance, rating, opening times, approval, delivery radius and compliance profile |
| `products` | Shop catalogue, integer paise prices/MRP, optional photo URL, unit, inventory, expiry and bulk fields |
| `shopping_carts`, `cart_items` | One persistent cart per customer; item quantities reference live products |
| `saved_lists`, `saved_list_items` | Customer lists and editable item preferences |
| `checkouts` | Customer order group, address/slot/payment snapshots, discount and reconciled integer-paise totals |
| `orders`, `order_items` | One child order per shop, product/price snapshots and stock-deduction state |
| `order_events` | Timestamped confirmation, packing and ready-for-pickup timeline |
| `payments` | One payment record per checkout; dev-only records do not charge money |
| `coupons` | Active coupon rules; sample `DELTA10` is seeded for local use |
| `reviews` | Customer rating/comments for a shop |
| `suppliers`, `purchase_orders`, `purchase_order_items` | Supplier directory, shop restock orders and idempotent stock receipt |
| `shop_staff` | Shop-team membership with role and active state |
| `missed_demands` | Aggregated products customers request but a shop does not carry |
| `notifications` | In-app notifications, read state and recipient |

`is_sample` marks seeded marketplace records so the reset command removes only sample data. The initial Alembic revision creates this schema explicitly as `0001_initial`.

## API list

All routes are prefixed with `/api/v1`; interactive OpenAPI is at `/docs`.

| Method | Route | Access | Use |
|---|---|---|---|
| GET | `/health/live` | Public | Process liveness |
| GET | `/health/ready` | Public | Database readiness |
| POST | `/auth/otp/request` | Public | Start phone OTP challenge |
| POST | `/auth/otp/verify` | Public | Verify OTP and receive JWT |
| GET | `/auth/me` | Signed in | Read current user and role |
| GET | `/shops`, `/shops/{shop_id}` | Public | Browse/search approved shops |
| GET | `/products` | Public | Search in-stock products; optional `q`, `shop_id` |
| GET | `/offers` | Public | In-stock, discounted products with photos, ordered by discount |
| POST | `/lists/parse` | Customer | Parse a Hindi/English shopping list into editable item names, quantities and units (up to 50 items) |
| POST | `/matching/compare` | Customer | Compare live approved-shop stock, prices and up-to-three-shop split options |
| GET | `/cart` | Customer | Read this account's persistent cart and paise subtotal |
| POST | `/cart/items` | Customer | Add a product quantity; unavailable/out-of-stock items are rejected |
| POST | `/cart/items/batch` | Customer | Atomically add matched whole-unit items from a typed, photo or voice list |
| PATCH/DELETE | `/cart/items/{product_id}` | Customer | Change quantity or remove a product |
| DELETE | `/cart` | Customer | Clear the cart |
| GET/POST | `/addresses` | Customer | List or save the caller's delivery addresses |
| POST | `/coupons/quote` | Customer | Validate a coupon against the current subtotal |
| POST | `/checkouts` | Customer | Recheck stock/prices, create per-shop orders, apply coupon and clear cart atomically |
| GET | `/checkouts`, `/checkouts/{checkout_id}` | Customer | Read owned order history, totals, payment status and per-shop timeline |
| POST | `/checkouts/{checkout_id}/payment` | Customer | Record a development payment only after every shop confirms |
| POST | `/checkouts/{checkout_id}/cancel` | Customer | Cancel an eligible order and restore stock deducted at shop confirmation |
| GET | `/shop/orders?status=pending` | Shopkeeper/staff | Read orders belonging to the caller's shop |
| POST | `/shop/orders/{order_id}/decision` | Shopkeeper/staff | Accept and deduct stock, or reject and cancel the split checkout |
| POST | `/shop/orders/{order_id}/status` | Shopkeeper/staff | Advance a confirmed order through packing and ready |
| GET | `/shop/dashboard` | Shopkeeper/staff | Today’s sales and orders, low/out-of-stock, expiry, dead-stock and missed-demand alerts |
| GET/POST | `/shop/products` | Shopkeeper/staff | List inventory or add an item |
| PUT | `/shop/products/{product_id}` | Shopkeeper/staff | Edit product, pricing, stock thresholds, expiry and availability |
| POST | `/shop/products/{product_id}/stock` | Shopkeeper/staff | Safely adjust stock without allowing negative inventory |
| DELETE | `/shop/products/{product_id}` | Shopkeeper/staff | Deactivate an item while preserving order history |
| GET/PATCH | `/shop/profile` | Shopkeeper / owner | Read or update shop details, timings, delivery radius and compliance information |
| GET | `/shop/suppliers` | Shopkeeper/staff | List active suppliers |
| GET/POST | `/shop/purchase-orders` | Shopkeeper/staff | List or place a supplier restock order |
| POST | `/shop/purchase-orders/{order_id}/receive` | Shopkeeper/staff | Receive ordered quantities into stock once |
| GET/POST | `/shop/staff` | Shopkeeper / owner | List staff or add a user to the shop team |
| DELETE | `/shop/staff/{staff_id}` | Shopkeeper / owner | Deactivate a staff membership |
| GET | `/shop/earnings` | Shopkeeper/staff | Delivered sales, estimated commission and daily summaries |
| GET | `/notifications` | Customer | Read caller's in-app notifications |
| PATCH | `/notifications/{notification_id}/read` | Notification owner | Mark a notification read |
| GET/POST | `/lists` | Signed in | Read/create the caller's saved lists |
| GET | `/lists/{list_id}` | List owner | Read one owned saved list |
| PUT/DELETE | `/lists/{list_id}` | List owner | Replace/delete a saved list |
| GET | `/admin/shops?approved=false` | Admin | Review shops by approval status |
| PATCH | `/admin/shops/{shop_id}/approval` | Admin | Approve or reject a shop |

## Run locally with Docker (recommended)

Requirements: Docker Desktop with Compose enabled.

From PowerShell:

```powershell
cd C:\path\to\pdeepak020\local-shops-marketplace
Copy-Item backend\.env.example backend\.env
docker compose up --build
```

The API container applies Alembic migrations and seeds the database on startup. Visit `http://localhost:8000/docs`; check `GET /api/v1/health/ready` and `GET /api/v1/shops`. Seeded sample data includes 80 shops (10 in each of 8 categories), 800 products, users for each role, three saved lists, two past orders, reviews, suppliers, staff and a Delta 1 address. These shops, owners, prices, stock, reviews and orders are clearly marked sample data. Product prices and MRP are stored in paise.

If port 8000 is already in use, choose a free host port (for example 8003) before starting Compose:

```powershell
$env:API_PORT = "8003"
docker compose up --build
```

Use the same port in the Flutter `API_BASE_URL` below.

For example, with `API_PORT=8003`, run the web app with `--dart-define=API_BASE_URL=http://localhost:8003/api/v1`; for an Android phone use `--dart-define=API_BASE_URL=http://<computer-ip>:8003/api/v1`.

Sample catalog photos are hosted on Unsplash under its [license](https://unsplash.com/license), mapped only to matching product types; other products use an icon. They do not depict the exact merchant brand or package. Replace them with merchant-owned images before production. The home offer strip is calculated from live stock and each product's current price versus MRP; sample entries and photos are labeled as sample data.

To try sample OTP login, select English or हिन्दी, enter mobile number `9999900001`, request a code and use `123456` in development. The admin sample phone is `+919999900002`; the first shopkeeper is `+919999901001`. OTP is exposed only when `APP_ENV=development`; this static OTP must never be enabled in production. Seeded coupon `DELTA10` gives 10% off (up to ₹50) on carts of ₹500 or more.

## Run the Flutter customer app

Install Flutter 3.50 or newer and Android Studio with the Android SDK, then:

```powershell
cd C:\path\to\pdeepak020\local-shops-marketplace\customer_app
flutter pub get
flutter run -d android
```

For a browser preview, run the web app on the allowed development origin:

```powershell
flutter run -d chrome --web-port 3000 --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```

By default, Android emulators use `10.0.2.2` to reach the host API; iOS simulators and Flutter web use `localhost`. For a real phone on the same Wi-Fi, run with the computer's LAN IPv4 address:

```powershell
flutter run -d android --dart-define=API_BASE_URL=http://<computer-ip>:8000/api/v1
```

Keep Docker Compose running, allow inbound port 8000 on the development computer, select English or हिन्दी, and use sample customer mobile `9999900001` with OTP `123456`. Language choice is shown before mobile sign-in each time a signed-out login screen opens, with the last choice preselected. To try the shopkeeper workspace, sign out and log in with `9999901001` and OTP `123456`; shopkeeper accounts open their own dashboard and cannot navigate into customer routes. The app uses sample catalog data and development-only HTTP; do not expose it to the public internet. iOS builds require macOS, Xcode, CocoaPods and iOS 15.0 or later; this Windows workspace can build/test Android or web only.

Cart entries persist per account and totals are calculated from current server prices in integer paise. Checkout locks and rechecks stock and price, snapshots the selected address, splits cart items into shop orders and applies coupon/fees before clearing the cart. Stock is deducted only when the shop confirms; online payment cannot be recorded until every shop confirms. Development UPI/card payment records are explicitly marked as no-charge, and COD remains due on delivery. The sample delivery split is ₹10 customer fee plus ₹5 shop contribution per shop; replace these defaults with agreed marketplace pricing before production. The shopkeeper app provides protected order, inventory, supplier restock, profile/staff and earnings screens. Earnings apply a documented 5% estimate to delivered shop sales; no payout is initiated. Per-shop timeline and notifications are live, while rider assignment, route and delivery ETA appear only after a rider is assigned (rider workflow is a later phase). Photo OCR runs on-device in the Android/iOS app using Hindi Devanagari and Latin text recognition; speech input uses the device speech service. Browser preview supports typing and speech where the browser provides it, but photo OCR is mobile-only.

To stop services while retaining the PostgreSQL data volume:

```powershell
docker compose down
```

To intentionally erase the local database volume, including non-sample records:

```powershell
docker compose down -v
```

Use the app-level sample-only reset (preserves non-sample rows) by running:

```powershell
docker compose exec api python -m app.seed --reset
docker compose exec api python -m app.seed
```

## Run tests

The API tests use an isolated in-memory SQLite database and do not need Docker:

```powershell
cd C:\path\to\pdeepak020\local-shops-marketplace\backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m pytest -q
```

## Phone check for Phase 5

Install the debug app on an Android phone with `flutter run -d android`, using the LAN API URL command above. Find the computer's LAN IPv4 address with `ipconfig`; keep Docker Compose running and allow inbound TCP on the configured host API port (8000 by default) in the computer's firewall if prompted. Choose English or हिन्दी on the sign-in page, then use sample customer `9999900001` with development OTP `123456`. Try building a typed/photo/voice list → Compare shops → add matched items to cart, or browse a shop → add products to cart. The app flags custom, unavailable or fractional list items that cannot yet be represented as whole stock units. Open Cart → Continue to checkout, select the seeded Delta 1 address, choose a delivery slot and COD or UPI/card, and optionally try `DELTA10` on a subtotal of ₹500 or more. Submit the request and verify it says shops are checking availability and no online payment has been taken. Sign out and log in as shopkeeper `9999901001` with OTP `123456`; verify the role opens the shop dashboard, then use Stock to change a quantity, Orders to accept a pending shop order and mark packing/ready, Restock to create and receive a supplier order, and More to review shop details/team and earnings. Check the customer's tracking page for updated events; confirm stock changes only on acceptance and supplier receipt, order events/notifications update, totals reconcile, and cancellation restores accepted stock. The development payment is not a real charge; do not expose this API to the public internet. Android/iOS will request camera/photo-library and microphone/speech permissions when those inputs are used. iOS requires macOS, Xcode, CocoaPods and iOS 15.0 or later.

## Provider and deployment notes

- Replace `JWT_SECRET_KEY`, database credentials and development CORS origins before deployment. Configure secrets through the deployment environment, not committed files.
- OTP delivery intentionally has no live SMS provider configured. Add an SMS provider adapter before production and do not use development OTP mode outside local development.
- Redis is provisioned in Compose for cache and queue integration in subsequent phases.
- Razorpay is provider-ready but does not charge in development; production payments fail clearly until Razorpay credentials and provider calls are configured. FCM is not yet connected; order notices are persisted in the in-app notifications table. Google Maps routing and rider assignment remain later-phase work. No real payment or delivery is performed in development.
