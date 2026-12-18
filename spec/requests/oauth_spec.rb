require "rails_helper"

RSpec.describe "OAuth with Jumpseller" do
  it "redirects to Jumpseller's authorize page with a state" do
    get jumpseller_oauth_start_path

    uri = URI.parse(response.location)
    query = Rack::Utils.parse_query(uri.query)
    expect(uri.to_s).to start_with("https://accounts.jumpseller.com/oauth/authorize")
    expect(query).to include(
      "client_id" => "test-app-id",
      "redirect_uri" => "https://skeleton.example.com/auth/jumpseller/callback",
      "response_type" => "code",
      "scope" => "read_store read_hooks write_hooks read_products write_products read_orders read_customers read_jsapps write_jsapps"
    )
    expect(query["state"]).to be_present
  end

  it "installs the store, registers webhooks and opens the app" do
    store = nil

    expect { store = sign_in_through_jumpseller(store_id: 1234) }.to have_enqueued_job(SyncWebhooksJob)

    expect(store).to have_attributes(code: "demostore", name: "Demo Store", access_token: "access-token-from-jumpseller", installed?: true)
    expect(response).to redirect_to(root_path(store_id: 1234))
  end

  it "reinstalls a store that uninstalled the app" do
    create(:store, :uninstalled, jumpseller_store_id: 1234)

    store = sign_in_through_jumpseller(store_id: 1234)

    expect(store).to be_installed
    expect(Store.count).to eq(1)
  end

  it "drops logins from before the store reinstalled the app" do
    store = sign_in_through_jumpseller(store_id: 1234)
    store.mark_uninstalled!
    Stores::Install.call(code: "authorization-code")

    get root_path(store_id: 1234)

    expect_login_redirect
  end

  it "keeps the store's installation when it logs in again" do
    store = sign_in_through_jumpseller(store_id: 1234)

    expect { sign_in_through_jumpseller(store_id: 1234) }.not_to change { store.reload.installation_id }
  end

  it "returns to the page that needed a login" do
    get root_path(store_id: 1234, tab: "orders")
    sign_in_through_jumpseller(store_id: 1234, start_path: response.location)

    expect(response).to redirect_to("http://www.example.com/?tab=orders&store_id=1234")
  end

  it "forgets a login that wasn't finished within ten minutes" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    stub_jumpseller_token(grant_type: "authorization_code")

    travel 11.minutes
    get jumpseller_oauth_callback_path(code: "authorization-code", state: state)

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).to include("didn&#39;t match this browser session")
  end

  it "accepts each state only once" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    stub_jumpseller_token(grant_type: "authorization_code")
    stub_jumpseller_token_info(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))

    get jumpseller_oauth_callback_path(code: "authorization-code", state: state)
    get jumpseller_oauth_callback_path(code: "authorization-code", state: state)

    expect(response).to have_http_status(:unauthorized)
  end

  it "ignores return paths it can't parse or that are too long" do
    sign_in_through_jumpseller(store_id: 1234, start_path: jumpseller_oauth_start_path(return_to: "/\t/x"))
    expect(response).to redirect_to(root_path(store_id: 1234))

    sign_in_through_jumpseller(store_id: 1234, start_path: jumpseller_oauth_start_path(return_to: "/#{'a' * 2000}"))
    expect(response).to redirect_to(root_path(store_id: 1234))
  end

  it "keeps repeated query parameters of the page it returns to" do
    get root_path(store_id: 1234) + "&ids[]=1&ids[]=2&tag=a&tag=b"
    sign_in_through_jumpseller(store_id: 1234, start_path: response.location)

    expect(URI.parse(response.location).query).to eq("ids%5B%5D=1&ids%5B%5D=2&tag=a&tag=b&store_id=1234")
  end

  it "checks the store even when the return path was too long to keep" do
    get root_path(store_id: 999, pad: "a" * 2000)
    sign_in_through_jumpseller(store_id: 1234, start_path: response.location)

    expect(response.body).to include("different store")
  end

  it "explains a missing read_store scope during the login" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    stub_jumpseller_token(grant_type: "authorization_code")
    stub_jumpseller_token_info(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", status: 403)

    get jumpseller_oauth_callback_path(code: "authorization-code", state: state)

    expect(response.body).to include("read_store")
  end

  it "keeps at most five pending logins, so other sites can't fill the browser with cookies" do
    20.times { get jumpseller_oauth_start_path(return_to: "/#{'a' * 400}") }
    get jumpseller_oauth_start_path

    expect(request.cookies.keys.count { |name| name.start_with?("jumpseller_login_") }).to be <= OAuthController::PENDING_LOGINS_LIMIT
  end

  it "points at JUMPSELLER_SCOPES when Jumpseller rejects a scope" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")

    get jumpseller_oauth_callback_path(error: "invalid_scope", state: state)

    expect(response.body).to include("JUMPSELLER_SCOPES")
  end

  it "shows that Jumpseller is unavailable when the token endpoint is down during the login" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    stub_jumpseller_token(status: 502, response: "bad gateway", grant_type: "authorization_code")

    get jumpseller_oauth_callback_path(code: "authorization-code", state: state)

    expect(response).to have_http_status(:bad_gateway)
  end

  it "ignores a return path that leaves the app" do
    sign_in_through_jumpseller(store_id: 1234, start_path: jumpseller_oauth_start_path(return_to: "//evil.example.com/x"))

    expect(response).to redirect_to(root_path(store_id: 1234))
  end

  it "rejects a callback whose state does not match" do
    get jumpseller_oauth_start_path
    get jumpseller_oauth_callback_path(code: "authorization-code", state: "forged")

    expect(response).to have_http_status(:unauthorized)
    expect(Store.count).to eq(0)
  end

  it "explains when the merchant denies access" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")

    get jumpseller_oauth_callback_path(error: "access_denied", error_description: "<b>attacker text</b>", state: state)

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).to include("Access to your store was not granted")
    expect(response.body).not_to include("attacker text")
  end

  it "ignores error callbacks without a valid state" do
    get jumpseller_oauth_callback_path(error: "access_denied", error_description: "Call support at 555")

    expect(response.body).not_to include("555")
  end

  it "accepts the callback of an earlier login started in another tab" do
    get jumpseller_oauth_start_path
    first_state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    get jumpseller_oauth_start_path
    stub_jumpseller_token(grant_type: "authorization_code")
    stub_jumpseller_token_info(store_id: 1234)
    stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))

    get jumpseller_oauth_callback_path(code: "authorization-code", state: first_state)

    expect(response).to redirect_to(root_path(store_id: 1234))
  end

  it "explains when Jumpseller logged in a different store than the admin page" do
    get root_path(store_id: 999)
    sign_in_through_jumpseller(store_id: 1234, start_path: response.location)

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).to include("different store")

    get root_path(store_id: 1234)
    expect_login_redirect
  end

  it "saves nothing for the store Jumpseller logged in when it isn't the admin page's store" do
    other_store = create(:store, jumpseller_store_id: 1234)
    get root_path(store_id: 999)

    expect { sign_in_through_jumpseller(store_id: 1234, start_path: response.location) }.not_to have_enqueued_job(SyncWebhooksJob)

    expect(other_store.reload).to have_attributes(access_token: "valid-access-token", refresh_token: "valid-refresh-token")
    expect(a_request(:get, "#{JumpsellerHelpers::API_URL}/store/info.json")).not_to have_been_made
    expect(Store.find_by(jumpseller_store_id: 999)).to be_nil
  end

  it "shows the error page when the callback has no code" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")

    get jumpseller_oauth_callback_path(state: state)

    expect(response).to have_http_status(:unauthorized)
  end

  it "shows an error when the code exchange fails" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    stub_jumpseller_token(status: 400, response: { error: "invalid_grant" })

    get jumpseller_oauth_callback_path(code: "expired", state: state)

    expect(response).to have_http_status(:unauthorized)
  end

  it "shows that Jumpseller is unavailable when token info fails during the login" do
    get jumpseller_oauth_start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    stub_jumpseller_token(grant_type: "authorization_code")
    stub_request(:get, "#{JumpsellerHelpers::ACCOUNTS_URL}/oauth/token/info").to_return(status: 502, body: "<html>bad gateway</html>")

    get jumpseller_oauth_callback_path(code: "authorization-code", state: state)

    expect(response).to have_http_status(:bad_gateway)
  end
end
