require "rails_helper"

RSpec.describe "Home page" do
  it "sends visitors without a session through OAuth, remembering the page" do
    get root_path(store_id: 1234)

    expect_login_redirect
    expect(Rack::Utils.parse_query(URI.parse(response.location).query)["return_to"]).to eq("/?store_id=1234")
  end

  it "logs in again when a request doesn't say which store it is for" do
    sign_in_through_jumpseller(store_id: 1234)

    get root_path

    expect_login_redirect
  end

  it "keeps each store's login apart when two stores share a browser" do
    sign_in_through_jumpseller(store_id: 1234)
    sign_in_through_jumpseller(store_id: 5678, store_info: jumpseller_fixture("store_info").deep_merge("store" => { "code" => "otherstore", "name" => "Other Store" }))
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))

    get root_path(store_id: 1234)

    expect(response).to have_http_status(:ok)
    props = JSON.parse(Nokogiri::HTML(response.body).at_css("#app")["data-props"])
    expect(props["store"]["code"]).to eq("demostore")
    expect(Nokogiri::HTML(response.body).at_css('meta[name="jumpseller-store-id"]')["content"]).to eq("1234")
  end

  it "renders the store's details" do
    store = sign_in_through_jumpseller(store_id: 1234)
    create(:webhook, store: store)
    create(:webhook_delivery, store: store, processed_at: Time.current)

    get root_path(store_id: 1234)

    expect(response).to have_http_status(:ok)
    props = JSON.parse(Nokogiri::HTML(response.body).at_css("#app")["data-props"])
    expect(props["store"]).to include("name" => "Demo Store", "code" => "demostore")
    expect(props["webhooks"]).to eq([ { "event" => "product_updated", "registered" => true } ])
    expect(props["deliveries"].first).to include("event" => "product_updated", "status" => "processed", "hasPayload" => true)
    expect(response.body).not_to include("Blue T-Shirt")
    expect(response.body).not_to include("access-token-from-jumpseller")
  end

  it "logs in again when the admin opens the app for another store" do
    sign_in_through_jumpseller(store_id: 1234)

    get root_path(store_id: 999)

    expect_login_redirect
  end

  it "logs in again when Jumpseller revokes the token" do
    sign_in_through_jumpseller(store_id: 1234)
    travel 1.minute
    stub_jumpseller_api(:get, "store/info", status: 401)
    stub_jumpseller_token(status: 400, response: { error: "invalid_grant" }, grant_type: "refresh_token")

    get root_path(store_id: 1234)

    expect_login_redirect
  end

  it "shows an error instead of looping when Jumpseller rejects a fresh login" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", status: 401)
    stub_jumpseller_token(grant_type: "refresh_token")

    get root_path(store_id: 1234)

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).to include("rejected the app")
  end

  it "logs in again once the session is an hour old" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))

    travel 61.minutes
    get root_path(store_id: 1234)

    expect_login_redirect
  end

  it "logs in again to request scopes added to the configuration" do
    store = sign_in_through_jumpseller(store_id: 1234)
    store.update!(scopes: "read_store")

    travel 1.minute
    get root_path(store_id: 1234)

    expect_login_redirect
  end

  it "syncs webhooks as soon as the handler files change" do
    store = sign_in_through_jumpseller(store_id: 1234)
    create(:webhook, store: store, event: "product_updated")
    allow(WebhookHandler).to receive(:events).and_return(%w[order_paid product_updated])
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))
    travel 11.minutes

    expect { get root_path(store_id: 1234) }.to have_enqueued_job(SyncWebhooksJob).with(store)
    expect { get root_path(store_id: 1234) }.not_to have_enqueued_job(SyncWebhooksJob)
  end

  it "still opens the page when the webhook sync can't be queued, and tries again on the next request" do
    store = sign_in_through_jumpseller(store_id: 1234)
    create(:webhook, store: store, event: "product_updated", jumpseller_hook_id: nil)
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))
    travel 11.minutes
    allow(SyncWebhooksJob).to receive(:perform_later).and_return(false)

    get root_path(store_id: 1234)
    expect(response).to have_http_status(:ok)

    allow(SyncWebhooksJob).to receive(:perform_later).and_raise(ActiveRecord::StatementInvalid, "database is locked")
    get root_path(store_id: 1234)
    expect(response).to have_http_status(:ok)
    expect(SyncWebhooksJob).to have_received(:perform_later).twice
  end

  it "syncs again later when a hook failed to register" do
    store = sign_in_through_jumpseller(store_id: 1234)
    create(:webhook, store: store, event: "product_updated", jumpseller_hook_id: nil)
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))
    travel 11.minutes

    expect { get root_path(store_id: 1234) }.to have_enqueued_job(SyncWebhooksJob).with(store)
  end

  it "keeps the CSRF token when another store logs in, so other tabs can still save" do
    allow_any_instance_of(ActionController::Base).to receive(:protect_against_forgery?).and_return(true)
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))
    get root_path(store_id: 1234)
    token = session[:_csrf_token]

    sign_in_through_jumpseller(store_id: 5678)

    expect(token).to be_present
    expect(session[:_csrf_token]).to eq(token)
  end

  it "shows that Jumpseller is unavailable, and keeps the login, when the token endpoint is down" do
    store = sign_in_through_jumpseller(store_id: 1234)
    travel 1.minute
    store.update!(token_expires_at: 1.minute.ago)
    stub_jumpseller_token(status: 503, response: "down", grant_type: "refresh_token")

    get root_path(store_id: 1234)
    expect(response).to have_http_status(:bad_gateway)

    stub_jumpseller_token(grant_type: "refresh_token")
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))
    get root_path(store_id: 1234)
    expect(response).to have_http_status(:ok)
  end

  it "only takes the store from the query string, not from a request body" do
    sign_in_through_jumpseller(store_id: 1234)

    get root_path, params: { store_id: 1234 }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "text/html" }

    expect_login_redirect
  end

  it "answers JSON errors as JSON" do
    sign_in_through_jumpseller(store_id: 1234)
    travel 1.minute
    stub_jumpseller_api(:get, "store/info", status: 403)

    get root_path(store_id: 1234), headers: { "Accept" => "application/json" }

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body["error"]).to include("JUMPSELLER_SCOPES")
  end

  it "does not queue a second sync right after the install queued one" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))

    expect { get root_path(store_id: 1234) }.not_to have_enqueued_job(SyncWebhooksJob)
  end

  it "does not resync when the handlers match" do
    store = sign_in_through_jumpseller(store_id: 1234)
    WebhookHandler.events.each { |event| create(:webhook, store: store, event: event) }
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))
    travel 11.minutes

    expect { get root_path(store_id: 1234) }.not_to have_enqueued_job(SyncWebhooksJob)
  end

  it "shows an error page when Jumpseller fails" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", status: 503)

    get root_path(store_id: 1234)

    expect(response).to have_http_status(:bad_gateway)
  end

  it "explains a missing scope" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", status: 403)

    get root_path(store_id: 1234)

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("JUMPSELLER_SCOPES")
  end

  it "drops the store's login when a JSON request needs a new one, so the reload logs in" do
    sign_in_through_jumpseller(store_id: 1234)
    travel 1.minute
    stub_jumpseller_api(:get, "store/info", status: 401)
    stub_jumpseller_token(status: 400, response: { error: "invalid_grant" }, grant_type: "refresh_token")

    get root_path(store_id: 1234), headers: { "Accept" => "application/json" }
    expect(response).to have_http_status(:unauthorized)

    get root_path(store_id: 1234)
    expect_login_redirect
  end

  it "answers 403 instead of 401 to a JSON request rejected right after a login, so apiFetch doesn't reload in a loop" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", status: 401)
    stub_jumpseller_token(grant_type: "refresh_token")

    get root_path(store_id: 1234), headers: { "Accept" => "application/json" }

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body["error"]).to include("rejected the app")
  end

  it "answers 401 instead of redirecting JSON requests" do
    get root_path(store_id: 1234), headers: { "Accept" => "application/json" }

    expect(response).to have_http_status(:unauthorized)
  end

  it "can be framed by the Jumpseller admin" do
    get jumpseller_oauth_start_path

    expect(response.headers["Content-Security-Policy"]).to include("frame-ancestors 'self' https://*.jumpseller.com")
    expect(response.headers).not_to have_key("X-Frame-Options")
  end
end
