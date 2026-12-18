# Jumpseller App Template

A starting point for building a [Jumpseller](https://jumpseller.com) app. Clone it, run two commands, and you have an app that:

- installs on a store through OAuth,
- opens inside the Jumpseller admin,
- calls the Jumpseller API with tokens that refresh themselves,
- receives signed webhooks and the uninstall callback,
- uses the Jumpseller admin design system, so it looks like part of the admin,
- comes with working examples: products (list, edit, product page panel), orders, customers, an `order_paid` webhook handler and a storefront script. Keep the ones you need and delete the rest.

Built with Rails 8, React 18 and SQLite. You don't need to install a database server or Redis.

## Requirements

- Ruby 4.0 (see `.ruby-version`)
- Node.js 22.12 or newer
- [ngrok](https://ngrok.com/download), signed in (`ngrok config add-authtoken <token>`) and with a free static domain. Jumpseller needs a public HTTPS URL to open your app and send webhooks.
- A Jumpseller store you own, and an account on the [Jumpseller Partners portal](https://partners.jumpseller.com)
- A read-only token for the `@jumpseller/admin-ui` package (from the page where you found this repository)

## Quick start

1. **Clone and set up.**

   ```bash
   git clone https://github.com/Jumpseller/jumpseller-app-template.git my-jumpseller-app
   cd my-jumpseller-app
   bin/setup
   ```

   `bin/setup` asks for your UI package token (or reuses `JUMPSELLER_NPM_TOKEN` if your shell already exports it) and ngrok domain. It prints the URLs for the next step, then asks for your App ID and Secret. It then installs everything, prepares the database and builds the JavaScript. Everything it asks for is saved in `.env`.

2. **Create the app in the Partners portal** (bin/setup pauses for this). Go to Apps > Create App, attach it to your store, and fill in:

   | Field         | Value                                             |
   | ------------- | ------------------------------------------------- |
   | App URL       | `https://<your-domain>/`                          |
   | Redirect URL  | `https://<your-domain>/auth/jumpseller/callback`  |
   | Uninstall URL | `https://<your-domain>/webhooks/app_uninstalled`  |
   | Product redirect URL (optional) | `https://<your-domain>/product_panel` |

   The Product redirect URL only matters for the [product panel example](#examples).

   Copy the **App ID** and **App Secret** back into `bin/setup`.

3. **Run it.**

   ```bash
   bin/dev
   ```

   This starts the Rails server, the background job worker, the JavaScript watcher and the ngrok tunnel together.

4. **Install it.** In your store admin, open Apps, find your app and install it. It opens inside the admin and shows your store's details.

5. **Try a webhook.** Edit any product in the admin, then reload the app. The `product_updated` delivery shows up in the list.

6. **Look around.** The links at the top of the app open the [examples](#examples).

## How it works

![How the app works: the Jumpseller admin opens the app in an iframe, the app logs in through Jumpseller OAuth and returns to the page asked for; Jumpseller posts webhooks and the uninstall callback to the app](docs/how-it-works.svg)

- **The admin passes no signed data.** The iframe only receives `store_id` and `locale`, and you must not trust them. The app runs the OAuth flow inside the iframe instead: Jumpseller skips the consent screen when the store already granted your scopes, so it's quick. The cookie session (`SameSite=None; Secure`) keeps one login per store (`StoreLogins`), so two stores open in the same browser don't mix. Every request names its store with `store_id`: links built with Rails helpers add it, and so does `apiFetch` on the React side. The app logs in again after an hour, or as soon as `JUMPSELLER_SCOPES` asks for scopes the store hasn't granted yet.
- **Tokens.** Access tokens last an hour. `Store#fresh_access_token` refreshes them just before they expire, and `Jumpseller::ApiClient` retries once with a new token if the API answers 401. Tokens are encrypted in the database.
- **Webhooks.** There is one webhook per handler file in `app/webhook_handlers/`. On every login, `SyncWebhooksJob` makes the store's hooks match those files, and moves them to the current `APP_URL`. Each hook gets its own random signing token. Incoming deliveries are checked against `Jumpseller-Signature` and rejected if older than five minutes. A delivery id that was already received is not processed again, but Jumpseller's retries come with new ids, so handlers can still run twice. The home page lists the last 10 deliveries and shows their payloads; the app clears the payloads of older processed deliveries (`WebhookDelivery::KEPT_PAYLOADS`) and deletes deliveries after 30 days, so it doesn't keep customer data it doesn't need.
- **Uninstall.** Jumpseller posts to your Uninstall URL (with the store's id added to it), signed with your App Secret. The app deletes the store's tokens, webhooks and received deliveries. Jumpseller already revoked the tokens and hooks on its side.
- **Older apps.** Apps created in the Partners portal on or before 2026-12-14 sign webhooks and the uninstall callback with the store's `hooks_token` instead. The app accepts both, so it works either way.

## Examples

Each example is a small, complete feature with specs against stubbed API responses. Use them as patterns, then delete what you don't need.

| Example | What it shows | Files | Scopes |
| --- | --- | --- | --- |
| Products | A paginated list with a search by name or SKU, links to each product in the admin (`components/AdminLink.jsx`), and an edit dialog that saves price and stock through JSON actions with `apiFetch`: on the product, or on each variant when it has variants (stock edits apply to the store's main stock location) | `products_controller.rb`, `product_variants_controller.rb`, `concerns/product_props.rb`, `concerns/price_and_stock_editing.rb`, `pages/Products.jsx`, `pages/products.css`, `components/ProductForm.jsx` | `read_products`, `write_products` |
| Product panel | The page Jumpseller opens on a product's page in the admin, with `product_id` | `product_panels_controller.rb`, `pages/ProductPanel.jsx`, and from Products: the concerns, `product_variants_controller.rb`, `components/ProductForm.jsx`, `pages/products.css`, and the `update` actions and routes | `read_products`, `write_products` |
| Orders | A list with a search (by order number, customer name or email), links to each order in the admin, and a status filter taken from a fixed list | `orders_controller.rb`, `pages/Orders.jsx` | `read_orders` |
| Customers | A paginated list with a search by name or email (Jumpseller matches emails when the search has an `@`, and names through the customer's addresses) | `customers_controller.rb`, `pages/Customers.jsx` | `read_customers` |
| Order paid | A webhook handler | `webhook_handlers/order_paid_handler.rb` | none of its own |
| Storefront script | Adds a script to every page of the store's public storefront | `storefront_scripts_controller.rb`, `services/storefront_script.rb`, `pages/StorefrontScript.jsx`, `pages/storefront_script.css`, `public/storefront.js` | `read_jsapps`, `write_jsapps` |

Each also has its specs in `spec/` and fixtures in `spec/fixtures/jumpseller/`.

**Product panel.** Set the app's Product redirect URL in the Partners portal to `https://<your-domain>/product_panel`. The panel then shows up on each product's page in the admin. Jumpseller adds `store_id`, `locale` and `product_id`, or a `cache_key` instead of `product_id` when the merchant picked several products (only if the app enables multiple product selection in the Partners portal); the example handles one product at a time. Like `store_id`, `product_id` is just a hint: the API call uses that store's token, so another store's product id gets a 404.

**Storefront script.** The page installs `public/storefront.js` through the JsApps API: Jumpseller then adds `<script async src="…">` to the storefront's pages (not to the checkout steps). The script runs on the merchant's public store, so keep it small, keep secrets and tracking out of it, and make it fail quietly. Its URL carries a hash of the file (`/storefront.js?v=…`), because browsers cache files from `public/` for a year: after you change the script and deploy, open the page and click Install again so stores load the new version. Each app has one script per template and element (here `layout` and `body`), and installing again replaces it. Jumpseller removes the scripts when the store uninstalls the app. Script URLs must be HTTPS.

**Removing an example.** Delete its files and specs, its route in `config/routes.rb`, its entry in `app/javascript/pages/index.js` and in the navigation in `app/javascript/components/AppPage.jsx`, and the scopes only it uses from `JUMPSELLER_SCOPES` in `.env`, `.env.example` and `.env.test`, and from its default in `config/application.rb` (and from the token fixture, `spec/requests/oauth_spec.rb` and `spec/factories/stores.rb`). The admin-locale specs in `spec/requests/products_spec.rb` visit `/orders`, so point them at another page if you remove Orders. Then remove or rewrite the lines in this README and in `AGENTS.md` that point at its files, so they don't send you or an AI agent to code that's gone. Products and the product panel share files: to keep only the panel, keep the shared files (including the `product` and `products` fixtures) and `ProductVariantsController`, keep `products_controller.rb` with only its `update` action and its `PUT /products/:id` specs, and change its route to `only: :update`. Without Products and Orders, `components/AdminLink.jsx`, `admin_url` and `remember_admin_locale` in `ApplicationController`, `ADMIN_LOCALES`, `Store#admin_url` and `JUMPSELLER_ADMIN_DOMAIN` are unused too, with their specs and settings. Deleting `order_paid_handler.rb` also removes the `order_paid` hook from every store at the next sync.

## Project structure

```
app/
  controllers/
    concerns/jumpseller_authentication.rb  current_store, re-login when needed
    oauth_controller.rb                    install and login flow
    home_controller.rb                     the page shown in the admin
    webhook_deliveries_controller.rb       a webhook payload, for the home page
    products_controller.rb, …              the examples (see above)
    webhooks_controller.rb                 receives and verifies webhooks
    uninstalls_controller.rb               uninstall callback
  models/
    store.rb                               one row per installed store, holds the tokens
    store_logins.rb                        which stores this browser is logged in to
    webhook.rb                             hooks registered on Jumpseller
    webhook_delivery.rb                    webhooks received
  services/jumpseller/
    oauth.rb                               authorize URL, token exchange and refresh
    api_client.rb                          API calls: auth, retries, rate limits, pages
    webhook_signature.rb                   signature checks
  services/stores/install.rb               what happens after OAuth succeeds
  services/storefront_script.rb            the storefront script example
  jobs/                                    sync webhooks, process and purge deliveries, retry crashed jobs
  webhook_handlers/                        one file per webhook event you handle
  javascript/
    application.jsx                        mounts React pages
    pages/                                 one React component per page
    components/AppPage.jsx                 page layout and the app's navigation
    components/                            also SearchBar, Pager, AdminLink, CopyButton, ProductForm
    lib/api.js                             apiFetch, for JSON calls to the app
    lib/list_url.js                        changes a list page's search and page in the URL
public/storefront.js                       the storefront script example
spec/                                      RSpec, with WebMock stubs of Jumpseller
```

## Building your app

### Call the API

```ruby
current_store.api.get("products", page: 1, limit: 50, fields: "id,name,price")   # only the fields you show
current_store.api.put("products/123", product: { stock: 10 })
store.api.each_page("orders") { |item| item["order"] }           # in a job: walks every page, 100 at a time
```

Responses are the parsed JSON, wrapped the way Jumpseller wraps them (`{ "product" => { … } }`). Errors raise `Jumpseller::ApiClient::Unauthorized` (the app logs in again), `Forbidden` (a missing scope; the page explains it), `NotFound` (a 404 page), `RateLimited` (after the client waited and retried; its subclass `QuotaExceeded` means an endpoint's own quota, like the 100 order searches an hour, and is raised at once), `BadRequest` and `UnprocessableEntity` (validation errors, with Jumpseller's answer in `error.body`; rescue them in your form actions, or the page says Jumpseller didn't answer), `PaymentRequired`, or `Error` for anything else. `RateLimited`, `BadRequest`, `UnprocessableEntity`, `PaymentRequired` and `Error` that you don't rescue show a "Jumpseller didn't answer" page. To `apiFetch`, every one of them answers `{ error }` JSON, except `Unauthorized`, which answers 401 so the page reloads and logs in again.

When a save fails, Jumpseller usually answers 400 with a `message`, but many endpoints answer **404** with a message. `PriceAndStockEditing` (used by `ProductsController` and `ProductVariantsController`) shows how to turn both into a readable error for the form. It recognises the 404 by its "Could not save" prefix, which is reliable for products; other endpoints may word it differently or in the store's language, so check what yours returns. Messages may contain HTML entities (`&#39;`); unescape them before showing them.

Ask only for the scopes you need, in `JUMPSELLER_SCOPES` in `.env`. Keep `read_store`, `read_hooks` and `write_hooks`: the login and webhook setup use them. After you add scopes, the next page load inside the admin logs in again and asks the store to approve them. Removing a scope doesn't log in again: the store's token keeps it until the next login, the next time someone opens the app without a current login (logins last an hour per browser). Token refreshes keep the old grant, so if nobody opens the app, background jobs and webhook handlers keep the scope too. See the [API reference](https://api.jumpseller.com/openapi) for every endpoint and the scope it needs.

### Add a page

1. Add a route and a controller action that calls `render_page("Invoices", { invoices: … })`.
2. Create `app/javascript/pages/Invoices.jsx`, wrap it in `AppPage`, then import it and add it to `pages` in `app/javascript/pages/index.js`.
3. Add it to the navigation in `app/javascript/components/AppPage.jsx`.

`OrdersController` and `Orders.jsx` are a complete example: `current_page` reads `?page=` and `search_query` reads `?query=`, `fields` keeps the response small, the status filter only accepts values from a fixed list, `SearchBar` and `Pager` change the URL, and a search uses Jumpseller's `orders/search` endpoint, which answers `{ count, orders }` with unwrapped items.

Controllers that inherit from `ApplicationController` require a signed-in store; use `current_store` inside them.

To load or save data from React, add a JSON action and call it with `apiFetch` from `app/javascript/lib/api.js`. It adds the `store_id`, the CSRF token and `Accept: application/json`, and reloads the page to log in again when the session expires:

```jsx
import { apiFetch } from "../lib/api";

const { product } = await apiFetch("/products/123", { method: "PUT", body: { product: { stock: 10 } } });
```

`ProductForm.jsx` shows the whole round trip, including Jumpseller's validation errors.

### Handle a webhook

Create `app/webhook_handlers/<event>_handler.rb`. `order_paid_handler.rb` is an example; to handle new customers, for instance:

```ruby
class CustomerCreatedHandler < WebhookHandler
  def call
    customer = payload.fetch("customer", payload)
    Rails.logger.info("[webhooks] store #{store.code} has a new customer #{customer['id']}")
  end
end
```

That's all: the next time a store opens the app, `SyncWebhooksJob` registers the `customer_created` hook. Delete the file and the hook is removed. To update every installed store right away (for example after a deploy), run `bin/rails stores:sync_webhooks`. Receiving an event needs no scope of its own; add to `JUMPSELLER_SCOPES` only the scopes of the API calls your handler makes (for example `read_customers` to fetch more about the customer).

Handlers run in a background job. When one raises, the error shows on the home page and the job tries again after 1 minute, 5 minutes, 30 minutes, 2 hours and 6 hours, then gives up and marks the delivery failed. A `Jumpseller::ApiClient::Forbidden` (a missing scope) fails at once, since retrying won't help. Jobs live in the database (Solid Queue), so retries survive restarts, and `RetryCrashedJobsJob` puts back jobs whose worker crashed, up to three times per job. Jumpseller also resends deliveries it couldn't deliver, so write handlers that are safe to run twice for the same change.

### Use the design system

Import components one at a time:

```jsx
import { Button } from "@jumpseller/admin-ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@jumpseller/admin-ui/card";
```

Browse them all in the [component catalog](https://ui.jumpseller.com/admin-design-system-v2). Components bring their own styles. Tailwind isn't set up in this project, so put your page layout CSS in `app/javascript/application.css`, or in a CSS file next to the page that imports it (see `pages/products.css`).

## Tests and checks

```bash
bundle exec rspec     # specs; Jumpseller is stubbed with WebMock, no network
bin/rubocop           # Ruby style
bin/brakeman          # security scan
bin/ci                # all of the above, plus the gem audit and the JavaScript build
```

Stubs of Jumpseller's responses live in `spec/fixtures/jumpseller/`, and the helpers to use them are in `spec/support/`. `stub_jumpseller_api(:get, "products", response: …)` only matches a request without a query string; pass `query: { "page" => "1" }` to match one with parameters.

## Deploying

Any host that runs Rails works. In production:

- Set the same variables as `.env`, plus `SECRET_KEY_BASE`, and set `APP_URL` to your production domain. Puma listens on `PORT`; `APP_PORT` in `.env` only sets the port `bin/dev` uses.
- Update the URLs in the Partners portal to the production domain, then run `bin/rails stores:sync_webhooks` so every store's webhooks move to the new URL.
- Background jobs run inside Puma when `SOLID_QUEUE_IN_PUMA=1`, or as a separate `bin/jobs` process.
- The databases are SQLite files in `storage/`, which must be on a persistent disk. For several servers, switch `config/database.yml` to PostgreSQL and add the `pg` gem.
- `JUMPSELLER_NPM_TOKEN` must also be available when the host builds the app: `assets:precompile` installs the JavaScript packages.
- Use a separate app in the Partners portal for production. One app's hooks follow whichever `APP_URL` last synced them, so sharing an app between your laptop and production moves the hooks back and forth.
- The GitHub Actions workflow runs on pull requests and on pushes to `main` or `master`. Add your UI package token as the `JUMPSELLER_NPM_TOKEN` repository secret (and as a Dependabot secret). Pull requests from forks don't get secrets, so CI runs their specs against an empty JavaScript build.

## Troubleshooting

- **The app keeps going back to the login, or shows a blank frame.** The browser is blocking third-party cookies for your domain. This affects Safari and Chrome's stricter modes. Allow cookies for your app's domain, or test in a regular Chrome window.
- **`npm install` fails with 401 or 404.** `JUMPSELLER_NPM_TOKEN` in `.env` is missing or wrong. Run `bin/setup` again after fixing it.
- **ngrok shows a "You are about to visit" page inside the admin.** That's ngrok's free-plan warning. Click Visit Site once; ngrok remembers it for that browser.
- **`bin/dev` stops with `ERR_NGROK_334` ("endpoint is already online").** Another ngrok is already using your domain, often one left running for another project. A free ngrok account has one static domain and runs it in one place at a time: stop the other ngrok (`pgrep -lf ngrok` finds it), then run `bin/dev` again.
- **Webhooks never arrive.** Webhook URLs must be public HTTPS, so ngrok must be running. Hooks are registered when a store opens the app; the home page shows whether each one is registered. A hook that stays "Pending" is retried every 10 minutes while the app is open; check the log for `[webhooks]`. Jumpseller refuses a second app's hook for the same event and URL, so give each Partners app (development, staging, production) its own `APP_URL`.
- **"The login didn't match this browser session".** The login's cookie was lost between the redirect and the callback, usually for the same cookie reason as above, or the login took more than 10 minutes.
- **Webhooks for one store get 401 after its store code changed.** Deliveries only name the store by its code. Open the app from that store's admin once and it picks up the new code.
- **The storefront script doesn't run in development.** Check the browser console on the storefront. ngrok's free plan may answer script requests with its warning page instead of the script; a deployed app, or a paid ngrok plan, doesn't have that problem.
- **`db/queue_schema.rb` is suddenly empty.** `bin/rails db:migrate:reset` rewrites it from an empty queue database, because Solid Queue's tables come from that file, not from migrations. Restore it with `git checkout db/queue_schema.rb`, and use `bin/rails db:reset` instead.

## Links

- [API reference (OpenAPI)](https://api.jumpseller.com/openapi)
- [OAuth guide](https://jumpseller.com/support/oauth-2/)
- [Webhooks guide](https://jumpseller.com/support/webhooks/)
- [Partners portal](https://partners.jumpseller.com)
- [Design system catalog](https://ui.jumpseller.com/admin-design-system-v2)
