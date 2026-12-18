# AGENTS.md

Guidance for AI coding agents working on this Jumpseller app. Read README.md for setup; this file covers how the code fits together and the rules to keep it working.

## What this is

A Rails 8 app that Jumpseller merchants install from their store admin. It opens in an iframe inside the admin, talks to the Jumpseller REST API with OAuth tokens, and receives webhooks. The frontend is React pages built with the `@jumpseller/admin-ui` component library and bundled by esbuild.

## Commands

```bash
bin/setup                 # first-time setup; re-run after changing .env
bin/dev                   # Rails + job worker + JS watcher + ngrok tunnel
bundle exec rspec         # all specs
bundle exec rspec spec/requests/webhooks_spec.rb:25   # one example
bin/rubocop -a            # Ruby style (rubocop-rails-omakase)
bin/brakeman --no-pager   # security scan
npm run build             # build JS/CSS into app/assets/builds
bin/ci                    # everything CI runs
```

Run `bundle exec rspec` and `bin/rubocop` before you consider a change done. Request specs render the layout, so `npm run build` must have run at least once.

## Map

| Concern | Where |
| --- | --- |
| Settings from `.env` | `config/application.rb` (`config.x.jumpseller.*`) |
| Signed-in store, re-login | `app/controllers/concerns/jumpseller_authentication.rb` |
| OAuth install/login | `app/controllers/oauth_controller.rb`, `app/services/stores/install.rb`, `app/services/jumpseller/oauth.rb` |
| API client | `app/services/jumpseller/api_client.rb`, used as `store.api` |
| Webhook receive + verify | `app/controllers/webhooks_controller.rb`, `app/services/jumpseller/webhook_signature.rb` |
| Webhook registration | `app/jobs/sync_webhooks_job.rb` |
| Webhook handling | `app/jobs/process_webhook_job.rb` (retry schedule), `app/models/webhook_delivery.rb` (payload retention), `app/webhook_handlers/*_handler.rb`; payloads on the home page from `WebhookDeliveriesController` |
| Store logins in the session | `app/models/store_logins.rb`, pending logins in per-state cookies in `OAuthController` |
| Recurring jobs | `config/recurring.yml`, `app/jobs/retry_crashed_jobs_job.rb`, `app/jobs/purge_webhook_deliveries_job.rb` (deletes deliveries after 30 days) |
| React to Rails calls | `app/javascript/lib/api.js` (`apiFetch`, `withStoreId`) |
| Uninstall callback | `app/controllers/uninstalls_controller.rb` |
| React pages | `app/javascript/pages/*.jsx`, registered in `pages/index.js`, rendered with `render_page`; errors with `render_error_page` |
| Iframe headers | `config/initializers/content_security_policy.rb` (`frame-ancestors`), `config/application.rb` (session cookie, no `X-Frame-Options`) |
| Spec helpers and Jumpseller stubs | `spec/support/`, `spec/fixtures/jumpseller/` |
| Page layout and navigation | `app/javascript/components/AppPage.jsx`, `Pager.jsx`, `SearchBar.jsx`, `lib/list_url.js`; `current_page` and `search_query` in `ApplicationController` |
| Examples | products (`ProductsController`, `ProductVariantsController`, `PriceAndStockEditing`, `ProductForm.jsx`), product panel (`ProductPanelsController`), orders, customers, `OrderPaidHandler`, storefront script (`StorefrontScript`, `public/storefront.js`); README "Examples" lists every file |

## Rules

### Security
- Never trust `params[:store_id]` or any other iframe parameter on its own. `params[:store_id]` only picks which of the session's logins to use: `current_store` is set only when the OAuth callback logged that store in for this browser, during its current installation (`Store#installation_id`, cleared by the uninstall callback, so the next install gets a new one). Every request must carry `store_id`; Rails URL helpers add it (`default_url_options`), and React must use `apiFetch`/`withStoreId`. A request without a matching login logs in again.
- Every webhook endpoint must verify its signature before reading the payload. Keep `ActiveSupport::SecurityUtils.secure_compare` for comparisons.
- Tokens and signing secrets stay encrypted (`encrypts` in the models). Never log them, render them, or put them in props sent to React.
- Secrets come from ENV only. Never commit `.env` or hard-code credentials. Add new settings to `.env.example`, `.env.test` and `config.x.jumpseller`.
- Never redirect to a URL taken from params without checking it is a local path (see `OAuthController#local_path`).

### Jumpseller API
- Go through `store.api` (`Jumpseller::ApiClient`). Don't call HTTParty or Net::HTTP directly: the client handles token refresh (one at a time per store, since Jumpseller accepts each refresh token once), 401 retries, rate limits and errors.
- Paths are relative to `https://api.jumpseller.com/v1` and get `.json` appended: `store.api.get("orders/123")`.
- Request and response bodies are wrapped by resource: send `{ product: { … } }`, read `response["product"]`. Lists are arrays of wrapped items.
- Pages hold at most 100 items (`limit`, `page` from 1). Use `store.api.each_page` in jobs, not in requests.
- Rate limits: 20 requests a second and 800 a minute per store. The client waits and retries those 429s, then raises `RateLimited`. Jumpseller's proxy also limits each client IP, across every store the app serves. Some endpoints have their own quota (`orders/search`: 100 an hour); list them in `ApiClient::QUOTA_PATHS` so their 429 raises `QuotaExceeded` at once instead of retrying. Prefer webhooks and background jobs over polling or loops in requests.
- A 401 means the token is bad: the client refreshes once, then the user logs in again. A 403 means a missing scope or plan feature: it raises `Forbidden` and never triggers a login.
- Failed saves come back as 400 (`BadRequest`) or, in many endpoints, as 404 (`NotFound`) with a message; 422 is rare. In actions that save, rescue those, answer 422 JSON with the unescaped message, and re-raise 404s that mean "not found" (see `PriceAndStockEditing`, which tells them apart by the products endpoint's "Could not save" prefix; other endpoints may word or translate it differently). Check obvious input mistakes before calling Jumpseller.
- Ask only for the fields a page shows (`fields: "id,name,price"`), and paginate lists with `current_page` and `Pager` instead of loading every page in a request.
- Searches go to `<resource>/search` with `query` (read it with `search_query`). Their answers differ from the lists: `orders/search` and `customers/search` answer `{ count, orders }` / `{ count, customers }` with unwrapped items, and leave out the list key when nothing matches, so read it with `|| []` and page with `count`; `products/search` answers like `products`, and its `fields` also picks which fields to search (`name`, `sku`, `variants_sku`…; see `ProductsController::SEARCH_FIELDS`). `orders/search` allows 100 requests an hour per store and ignores queries under 3 characters: search on submit, never as the merchant types, and rescue `QuotaExceeded` (see `OrdersController`). Strip a leading `#` from order numbers. Searches also match fields a list may not show (billing and shipping names, an order's products), so say so on the page.
- Products with variants keep price and stock on each variant: Jumpseller ignores a product-level `price` for them and still answers 200. Update variants with `PUT products/:id/variants/:variant_id` and `{ variant: { … } }`. Jumpseller then recalculates the product's price and stock from its variants, so read the product again after a variant save. That read can come from a lagging replica: trust the PUT's own answer for what you just saved (`ProductVariantsController#with_variant`).
- Jumpseller stores variant prices in a single-precision float, so whole prices above 16,777,216 can come back rounded (17072201 becomes 17072200). Show the price Jumpseller answers, not the one you sent (`ProductForm.jsx` notes the difference).
- Send `stock` only when the merchant changed it. Jumpseller writes it to the main stock location but reports the total across locations, so writing back the total you read inflates stock (see `ProductForm.jsx`).
- Never interpolate params into API paths. Pass filters as query parameters, allowed from a fixed list (`OrdersController::STATUSES`), and constrain ids in routes (`constraints: { id: /\d+/ }`).
- The template itself needs `read_store`, `read_hooks` and `write_hooks`; never remove them.
- Each endpoint needs a scope (e.g. `read_orders`). Add it to `JUMPSELLER_SCOPES` in `.env`, `.env.example`, `.env.test` and its default in `config/application.rb`, and to the scopes the specs expect in `spec/fixtures/jumpseller/token.json` and `spec/factories/stores.rb` (granted) and `spec/requests/oauth_spec.rb` (requested); mention it in the README if a feature needs it. Receiving a webhook event needs no scope; only the API calls a handler makes do. The full spec, with scopes per endpoint, is at https://api.jumpseller.com/openapi.

### Webhooks
- To handle an event, add `app/webhook_handlers/<event>_handler.rb` defining `<Event>Handler < WebhookHandler#call`. The file name is the registration: `SyncWebhooksJob` creates and removes hooks to match. Never create hooks by calling the API directly: the sync job deletes any hook of this app that has no handler, and deliveries can only be verified with a token saved in a `Webhook` row. Valid events: `order_updated order_pending_payment order_paid order_shipped order_canceled order_abandoned order_pickup_available order_in_preparation product_created product_updated product_deleted product_stock_updated customer_created customer_updated customer_deleted contact subscription_created subscription_updated subscription_canceled`.
- The app keeps the payloads of each store's last `WebhookDelivery::KEPT_PAYLOADS` deliveries, for the home page, and clears older processed ones. Don't store more customer data from payloads than a feature needs.
- Handlers run in `ProcessWebhookJob`, never in the request: Jumpseller times out after 15 seconds. Failed handlers are retried by `retry_on` in `ProcessWebhookJob` (`RETRY_DELAYS`); after the last attempt, or on `Forbidden`, the delivery is marked failed. Don't add other retry paths: Solid Queue keeps the jobs, `limits_concurrency` stops two runs of one delivery, and `RetryCrashedJobsJob` handles crashed workers. Jumpseller also resends failed deliveries with a new delivery id, so handlers must be safe to run twice.
- Apps created in the Partners portal after 2026-12-14 sign each hook with the token the app sent when registering it (`Webhook#token`). Older apps sign with the store's `hooks_token`. The verifier accepts either; keep both.

### Frontend
- Build UI with `@jumpseller/admin-ui` components, imported by subpath (`@jumpseller/admin-ui/card`). Check the catalog at https://ui.jumpseller.com/admin-design-system-v2 before writing a custom component.
- There is no Tailwind build. Utility classes you write yourself won't work; put layout CSS in `app/javascript/application.css`, or in a CSS file next to the page that imports it, and use the design tokens (`var(--muted-foreground)` and so on).
- Wrap every page in `AppPage` and add new sections to its navigation. Pages opened inside other admin screens (the product panel) pass `navigation={false}`.
- Link to admin pages with `AdminLink` and `admin_url` in `ApplicationController` (`Store#admin_url`, `JUMPSELLER_ADMIN_DOMAIN`, and the admin's `locale`, which the app keeps in the session when it is one of `ApplicationController::ADMIN_LOCALES`, the languages the admin has pages in). Products open in `products/v2/edit/<id>`, orders in `orders/edit/<order number>`; `target="_top"` opens them in the admin itself, outside the iframe.
- Iframe parameters other than `store_id`, such as the product panel's `product_id`, are hints too: check their format, and rely on the store's token to scope what the API returns.
- Server data reaches React only as props from `render_page`. Keep props small and free of secrets. For interactive pages, add JSON endpoints behind `ApplicationController` and call them with `apiFetch` (adds `store_id`, the CSRF token and `Accept: application/json`, and reloads on 401). Never call `fetch` directly.

### Specs
- Specs never touch the network (`WebMock.disable_net_connect!`). Stub Jumpseller with `stub_jumpseller_api(:get, "orders", response: …)`, and put realistic responses in `spec/fixtures/jumpseller/<name>.json`. Shape them after the examples in the OpenAPI spec.
- Use `sign_in_through_jumpseller(store_id:)` in request specs; it runs the real OAuth flow against stubs.
- `stub_jumpseller_api` without `query:` only matches a request with no query string. Pass `query: { "page" => "1" }` (any subset of the parameters) when the code sends some.
- Add a request spec for every new endpoint and a spec for every webhook handler. Cover the unauthenticated or invalid-signature path too.

### Style
- Follow rubocop-rails-omakase; `bin/rubocop -a` fixes most issues.
- Prefer clear names over comments.
- Keep controllers thin: put API workflows in `app/services/` and slow work in `app/jobs/`.
- When you remove an example, also remove or rewrite the lines in this file and the README that cite its code (the rules cite `OrdersController`, `ProductForm.jsx` and others as patterns).

## Gotchas

- The app runs in a third-party iframe, so the session cookie is `SameSite=None; Secure` and needs HTTPS (ngrok in development). Browsers that block third-party cookies break the login; that's expected, not a bug in your change.
- Jumpseller rejects webhook URLs that are not HTTPS or that contain `localhost`, and probes them with a GET when registering. `GET /webhooks/jumpseller` returns 200 for that reason.
- Adding scopes to `JUMPSELLER_SCOPES` makes the next request log in again so the merchant can approve them; removing scopes doesn't, and the store's token keeps them until its next login. Logins also expire after an hour (`StoreLogins::LIFETIME`). Anything that needs a new login first drops that store's login, so a reload always goes through OAuth.
- After adding or removing a handler, or changing `APP_URL`, run `bin/rails stores:sync_webhooks` to update every installed store.
- Jobs run on Solid Queue in development too, in the `jobs` process that `bin/dev` starts (database `storage/development_queue.sqlite3`). Recurring jobs are in `config/recurring.yml`. Specs use the test adapter, with the Solid Queue tables in `storage/test_queue.sqlite3`.
- Solid Queue's tables come from `db/queue_schema.rb`, not migrations. Use `bin/rails db:reset`, never `db:migrate:reset`, which empties that file.
- `GET /jsapps` answers 404 when the app has no scripts; `StorefrontScript` treats that as an empty list. One script per app, template and element: posting again replaces its URL.
- `public/` files are cached for a year in production. `StorefrontScript.url` adds a hash of the file, so changing the script needs a new Install for each store.
- `rescue_from` handlers run last-declared first. A controller that adds `rescue_from Jumpseller::ApiClient::Error` hides the concern's `Unauthorized` handler and breaks re-login; rescue the specific subclass you mean instead.
