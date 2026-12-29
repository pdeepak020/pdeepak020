# MarketPlace

Flutter app for customers, shopkeepers, riders and admins plus the backend for the Delta 1, Greater Noida marketplace. Customers can browse shops/products, maintain a persistent cart and saved lists, build typed/photo/voice shopping lists, compare shops, split checkout, select delivery slots and track orders. Shopkeepers can review live orders, manage stock and shop details, follow missed demand, place supplier restock orders, manage staff and review estimated earnings. Riders accept packed orders, collect them and complete delivery, including cash. Admins approve shops and manage riders.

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
| `products` | Shop catalogue, brand, pack size, integer paise prices/MRP, optional photo URL and pack nutrition per 100 g/100 ml, unit, inventory, expiry and bulk fields |
| `shopping_carts`, `cart_items` | One persistent cart per customer; item quantities reference live products |
| `saved_lists`, `saved_list_items` | Customer lists and editable item preferences |
| `checkouts` | Customer order group, address/slot/payment snapshots, discount and reconciled integer-paise totals |
| `orders`, `order_items` | One child order per shop, assigned rider, product/price snapshots and stock-deduction state |
| `order_events` | Timestamped timeline from confirmation to delivery |
| `payments` | One payment record per checkout; dev-only records do not charge money |
| `coupons` | Active coupon rules; sample `DELTA10` is seeded for local use |
| `reviews` | One rating/comment per customer and shop, allowed after a delivered order |
| `brand_ratings` | One customer's stars for a brand of one item, counted for every shop |
| `suppliers`, `purchase_orders`, `purchase_order_items` | Supplier directory, shop restock orders and idempotent stock receipt |
| `shop_staff` | Shop-team membership with role and active state |
| `missed_demands` | Aggregated products customers request but a shop does not carry |
| `notifications` | In-app notifications, read state and recipient |
| `credit_accounts`, `credit_entries` | A shop's credit book: who owes money, and each amount given or paid |

`is_sample` marks seeded marketplace records so the reset command removes only sample data. The initial Alembic revision creates this schema explicitly as `0001_initial`.

## API list

All routes are prefixed with `/api/v1`; interactive OpenAPI is at `/docs`.

| Method | Route | Access | Use |
|---|---|---|---|
| GET | `/health/live` | Public | Process liveness |
| GET | `/health/ready` | Public | Database readiness |
| POST | `/auth/otp/request` | Public | Start phone OTP challenge |
| POST | `/auth/otp/verify` | Public | Verify OTP and receive JWT |
| GET/PATCH | `/auth/me` | Signed in | Read current user and role, or change the display name |
| POST | `/shops/register` | Customer | Create a shop awaiting approval from its details and GST number (or PAN); the account becomes a shopkeeper |
| POST | `/riders/register` | Customer | Become a rider with the rider ID an admin gave to this phone number |
| GET | `/shops/{shop_id}/reviews` | Public | Read reviews of an approved shop |
| PUT | `/shops/{shop_id}/reviews/mine` | Customer | Rate a shop after a delivered order |
| PUT | `/products/{product_id}/rating` | Customer | Rate the brand of a delivered item |
| GET | `/rider/deliveries/available` | Rider | Packed orders without a rider; customer contact details are hidden |
| POST | `/rider/deliveries/{order_id}/claim` | Rider | Accept a delivery (up to five active) |
| GET | `/rider/deliveries` | Rider | The caller's deliveries |
| POST | `/rider/deliveries/{order_id}/status` | Assigned rider | Mark picked up, then delivered; cash orders need `cash_collected` |
| GET | `/rider/summary` | Rider | Today's and this week's deliveries, and cash collected today |
| GET | `/shops`, `/shops/{shop_id}` | Public | Browse/search approved shops |
| GET | `/products` | Public | Search in-stock products; optional `q`, `shop_id` |
| GET | `/catalogue/home` | Customer | Aisles, the fastest delivery time, and the daily, offer and healthy rows on Home |
| GET | `/catalogue` | Customer | One card per brand and pack size with the best shop's price; optional `aisle`, `q`, `shop_id` |
| GET | `/catalogue/{product_id}` | Customer | One product with its health label, a healthier choice and the same item from other brands |
| GET | `/offers` | Public | In-stock, discounted products with photos, ordered by discount |
| POST | `/lists/parse` | Customer | Parse a Hindi/English shopping list into editable item names, quantities and units (up to 50 items) |
| POST | `/matching/compare` | Customer | Compare live approved-shop stock, prices and up-to-three-shop split options |
| GET | `/cart` | Customer | Read this account's persistent cart and paise subtotal |
| POST | `/cart/items` | Customer | Add a product quantity; unavailable/out-of-stock items are rejected |
| POST | `/cart/items/batch` | Customer | Atomically add matched whole-unit items from a typed, photo or voice list |
| PATCH/DELETE | `/cart/items/{product_id}` | Customer | Change quantity or remove a product |
| DELETE | `/cart` | Customer | Clear the cart |
| GET | `/cart/deals` | Customer | Better ways to buy the whole cart: best, cheapest, fastest and one-shop choices |
| PUT | `/cart/items` | Customer | Replace the whole cart in one step; used to take a deal and to undo it |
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
| GET | `/shop/insights` | Shopkeeper/staff | Sales trend, what to order soon, nearby prices, stock close to expiry, customers and best sellers |
| POST | `/shop/products/{product_id}/price` | Shopkeeper/staff | Change one price |
| GET/POST | `/shop/credit` | Shopkeeper/staff | Read the credit book, or add a customer |
| POST | `/shop/credit/{account_id}/entries` | Shopkeeper/staff | Record money given on credit or paid back |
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
| GET | `/admin/overview` | Admin | Shop, customer, rider and order counts |
| GET | `/admin/riders` | Admin | List riders |
| GET/POST | `/admin/rider-invites` | Admin | List unused rider IDs, or give one to a phone number |
| DELETE | `/admin/rider-invites/{invite_id}` | Admin | Cancel an unused rider ID |
| PATCH | `/admin/riders/{rider_id}` | Admin | Activate or deactivate a rider |

## Best deal

The same check runs for a list and for a cart filled from categories or shops.

- The backend prices the whole cart at up to 40 open shops that sell the items, alone and together. The search is exact (branch and bound): no group of up to 4 of those shops gives a better deal. It uses more than 4 shops only when no smaller group has everything.
- Each choice gets one score: total to pay with delivery, plus Rs 1 for each minute of waiting, plus Rs 15 for each extra shop, with a small push from the shop's rating. The lowest score is **Best deal**. **Cheapest** and **Fastest** are shown only when they are true.
- A list uses the same numbers, with up to 3 shops, and also counts the brand (see below).
- The cart shows each way to buy in a tab with its price and time, compared with the cart now. A price bar shows where the price stands when at least 2 other shops sell the whole cart. Shops, items, old prices and the bill are one tap away in small print.
- Brand and pack size stay the same. Only a one-shop choice may change a brand, and the app says so.
- One tap changes the cart and one tap undoes it. If an item would be missing, the app asks first.
- The rules are in `backend/app/services/deals.py`.

## Best brand

For each item in a list, the app also picks the brand.

- The score is the average stars from customers, plus up to one star for how many different people got it delivered in the last 90 days. A brand with only a few ratings stays close to the average.
- A brand the customer names always wins. A brand that costs more than 1.5 times the usual price is never picked for them.
- Without ratings or purchases, the lowest price decides, as before.
- **Cheapest** stays as a second choice and says how many items are another brand.
- The brand is saved with the order, so the customer, shop, rider and bill show the same brand. If it is finished, the shop has to offer a replacement and the customer answers.
- Customers rate brands with **Rate shop and brands** on a delivered order. The sample ratings are made up.
- The rules are in `backend/app/services/brands.py` and `shop_matching.py`.

## Lists by voice

- A pause works like a comma, so "milk … two bread … one kilo sugar" becomes three lines. The app keeps listening until the customer stops it, or after 12 seconds of silence.
- The built-in reader is free and works offline from any AI service. For lists said in full sentences, set `LIST_AI=claude` in `backend/.env`. It uses Claude Opus 5.6, sends only the list text to Anthropic, needs 30-day data retention there, and falls back to the built-in reader when it fails.
- Sign in for local use: `ant auth login   # or set ANTHROPIC_API_KEY, ant CLI: https://platform.claude.com/docs/en/cli-sdks-libraries/cli/quickstart`. In Docker or on a server, set `ANTHROPIC_API_KEY`.

## Sample accounts

The code is always `123456`. All of this is made up and only for testing.

| Who | Phone | What is there |
|---|---|---|
| Customer | `9999900001` | Saved lists and past orders |
| Shopkeeper | `9999901001` | Sharma Daily Needs: 30 days of orders, new orders, low, sold-out and expiring stock, supplier orders, credit book |
| Rider | `9999900003` | Also `9999905001` and `9999905002` |
| New rider | `9999905009` | Not registered yet: use rider ID `RD-DEMO77` |
| Admin | `9999900002` | Shop approvals and riders |

Run `python -m app.seed` on a new day to get fresh orders for that day.

## Brands and the health label

- The app shows one card per brand and pack size. It picks the shop: first a shop already in the cart, then the one shop that sells the most, so the customer pays fewer delivery fees.
- **Healthy / Okay / Have less** comes from the sugar, saturated fat and salt printed on the pack, per 100 g or 100 ml. The rules are in `backend/app/services/health.py`. It is a simple shopping guide, not medical advice. A product without pack numbers gets no label.
- Shopkeepers can type the pack size and pack numbers when they add a product.
- 119 of the sample products are real Indian packs. Their names, numbers and photos come from [Open Food Facts](https://world.openfoodfacts.org) (data under ODbL, photos under CC BY-SA) and are entered by volunteers, so some may be wrong. Prices, stock and shops are made up.
- Photos load from the Open Food Facts website. Before a real launch, use your shops' own photos.

After an update, run `alembic upgrade head` and `python -m app.seed` in `backend` to get the new columns and sample products.

## Run locally with Docker (recommended)

Requirements: Docker Desktop with Compose enabled.

From PowerShell:

```powershell
cd C:\path\to\pdeepak020\local-shops-marketplace
Copy-Item backend\.env.example backend\.env
docker compose up --build
```

The API container applies Alembic migrations and seeds the database on startup. Visit `http://localhost:8000/docs`; check `GET /api/v1/health/ready` and `GET /api/v1/shops`. Seeded sample data includes 80 shops (10 in each of 8 categories), about 2,760 products, users for each role, three saved lists, two past orders, reviews, suppliers, staff and a Delta 1 address. These shops, owners, prices, stock, reviews and orders are clearly marked sample data. Product prices and MRP are stored in paise.

If port 8000 is already in use, choose a free host port (for example 8003) before starting Compose:

```powershell
$env:API_PORT = "8003"
docker compose up --build
```

Use the same port in the Flutter `API_BASE_URL` below.

For example, with `API_PORT=8003`, run the web app with `--dart-define=API_BASE_URL=http://localhost:8003/api/v1`; for an Android phone use `--dart-define=API_BASE_URL=http://<computer-ip>:8003/api/v1`.

Sample shop photos are hosted on Unsplash under its [license](https://unsplash.com/license) and do not show the real shop. Pack photos come from Open Food Facts (see above); other products use an icon. Replace them with merchant-owned images before production. The home offer strip is calculated from live stock and each product's current price versus MRP; sample entries and photos are labeled as sample data.

To try sample OTP login, select English or हिन्दी, enter mobile number `9999900001`, request a code and use `123456` in development. The admin sample phone is `+919999900002`, the rider is `+919999900003` and the first shopkeeper is `+919999901001`. OTP is exposed only when `APP_ENV=development`; this static OTP must never be enabled in production. Seeded coupon `DELTA10` gives 10% off (up to ₹50) on carts of ₹500 or more.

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

Keep Docker Compose running, allow inbound traffic on the configured host API port, select English or हिन्दी, then choose Customer, Shopkeeper or Rider (admins use the smaller link below) before entering a mobile number. Each account type opens its own first page. The selected account type must match the role registered for that number; a mismatch is rejected and the user can choose the correct type and request a new code. Language choice appears before mobile sign-in on each signed-out login and the last language is preselected. Use sample customer `9999900001` or shopkeeper `9999901001`, with OTP `123456`; shopkeeper accounts open their own dashboard and cannot navigate into customer routes. The app uses sample catalog data and development-only HTTP; do not expose it to the public internet. iOS builds require macOS, Xcode, CocoaPods and iOS 15.0 or later; this Windows workspace can build/test Android or web only.

Cart entries persist per account and totals are calculated from current server prices in integer paise. Checkout locks and rechecks stock and price, snapshots the selected address, splits cart items into shop orders and applies coupon/fees before clearing the cart. Stock is deducted only when the shop confirms; online payment cannot be recorded until every shop confirms. Development UPI/card payment records are explicitly marked as no-charge, and COD remains due on delivery. The sample delivery split is ₹10 customer fee plus ₹5 shop contribution per shop; replace these defaults with agreed marketplace pricing before production. The shopkeeper app provides protected order, inventory, supplier restock, profile/staff and earnings screens. Earnings apply a documented 5% estimate to delivered shop sales; no payout is initiated. Per-shop timeline and notifications are live, and the assigned rider's name and phone appear while a delivery is in progress. Live rider location, route and ETA are not included. Photo OCR runs on-device in the Android/iOS app using Hindi Devanagari and Latin text recognition; speech input uses the device speech service. Browser preview supports typing and speech where the browser provides it, but photo OCR is mobile-only.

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

## Phone check

Install the debug app on an Android phone with `flutter run -d android`, using the LAN API URL command above. Find the computer's LAN IPv4 address with `ipconfig`; keep Docker Compose running and allow inbound TCP on the configured host API port in the computer's firewall if prompted. Choose English or हिन्दी, select Customer, then use sample customer `9999900001` with development OTP `123456`. Try building a typed/photo/voice list → Compare shops → add matched items to cart, or browse a shop → add products to cart. The app flags custom, unavailable or fractional list items that cannot yet be represented as whole stock units. Open Cart → Continue to checkout, select the seeded Delta 1 address, choose a delivery slot and COD or UPI/card, and optionally try `DELTA10` on a subtotal of ₹500 or more. Submit the request and verify it says shops are checking availability and no online payment has been taken. Sign out, choose Shopkeeper, and log in with `9999901001` and OTP `123456`; verify the role opens the shop dashboard, then use Stock to change a quantity, Orders to accept a pending shop order and mark packing/ready, Restock to create and receive a supplier order, and More to review shop details/team and earnings. Sign in as rider `9999900003` to accept the packed order, mark it picked up and delivered, then rate the shop from the customer's order. Check the customer's tracking page for updated events; confirm stock changes only on acceptance and supplier receipt, order events/notifications update, totals reconcile, and cancellation restores accepted stock. The development payment is not a real charge; do not expose this API to the public internet. Android/iOS will request camera/photo-library and microphone/speech permissions when those inputs are used. iOS requires macOS, Xcode, CocoaPods and iOS 15.0 or later.

## Provider and deployment notes

- Replace `JWT_SECRET_KEY`, database credentials and development CORS origins before deployment. Configure secrets through the deployment environment, not committed files.
- OTP delivery intentionally has no live SMS provider configured. Add an SMS provider adapter before production and do not use development OTP mode outside local development.
- Redis is provisioned in Compose for cache and queue integration in subsequent phases.
- Razorpay is provider-ready but does not charge in development; production payments fail clearly until Razorpay credentials and provider calls are configured. FCM is not yet connected; order notices are persisted in the in-app notifications table. Google Maps routing is not connected. No real payment or delivery is performed in development.
