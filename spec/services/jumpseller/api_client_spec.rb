require "rails_helper"

RSpec.describe Jumpseller::ApiClient do
  let(:store) { create(:store) }
  let(:client) { described_class.new(store) }

  before { allow(client).to receive(:sleep) }

  it "sends the store's bearer token and parses JSON" do
    stub = stub_jumpseller_api(:get, "store/info", response: jumpseller_fixture("store_info"))
      .with(headers: { "Authorization" => "Bearer valid-access-token" })

    expect(client.get("store/info").dig("store", "code")).to eq("demostore")
    expect(stub).to have_been_requested
  end

  it "accepts paths with a leading slash or a .json suffix" do
    stub = stub_jumpseller_api(:get, "products/1", response: { product: { id: 1 } })

    client.get("/products/1")
    client.get("products/1.json")

    expect(stub).to have_been_requested.twice
  end

  it "raises an API error when a success response isn't JSON" do
    stub_request(:get, "https://api.jumpseller.com/v1/store/info.json").to_return(status: 200, body: "<html>proxy</html>", headers: { "Content-Type" => "text/html" })

    expect { client.get("store/info") }.to raise_error(Jumpseller::ApiClient::Error, /isn't JSON/)
  end

  it "wraps a dropped connection as an API error" do
    stub_request(:get, "https://api.jumpseller.com/v1/store/info.json").to_raise(EOFError)

    expect { client.get("store/info") }.to raise_error(Jumpseller::ApiClient::Error, /EOFError/)
  end

  it "refuses query strings written into the path" do
    expect { client.get("products?status=available") }.to raise_error(ArgumentError, /query parameters/)
  end

  it "sends bodies as JSON" do
    stub = stub_jumpseller_api(:post, "hooks", response: { hook: { id: 1 } })
      .with(body: { hook: { event: "order_paid" } }.to_json, headers: { "Content-Type" => "application/json" })

    client.post("hooks", hook: { event: "order_paid" })

    expect(stub).to have_been_requested
  end

  it "refreshes the token once and retries after a 401" do
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/store/info.json")
      .with(headers: { "Authorization" => "Bearer valid-access-token" })
      .to_return(status: 401)
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/store/info.json")
      .with(headers: { "Authorization" => "Bearer access-token-from-jumpseller" })
      .to_return(status: 200, body: jumpseller_fixture("store_info").to_json, headers: { "Content-Type" => "application/json" })
    stub_jumpseller_token(grant_type: "refresh_token")

    expect(client.get("store/info").dig("store", "name")).to eq("Demo Store")
  end

  it "refreshes the token only once when a retried request is rate limited" do
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/store/info.json")
      .to_return({ status: 401 }, { status: 429, body: { message: "Rate Limit Exceeded." }.to_json, headers: { "Content-Type" => "application/json" } },
                 { status: 200, body: "{}", headers: { "Content-Type" => "application/json" } })
    refresh = stub_jumpseller_token(grant_type: "refresh_token")

    client.get("store/info")

    expect(refresh).to have_been_requested.once
  end

  it "raises Unauthorized when the refreshed token is also rejected" do
    stub_jumpseller_api(:get, "store/info", status: 401)
    stub_jumpseller_token(grant_type: "refresh_token")

    expect { client.get("store/info") }.to raise_error(Jumpseller::ApiClient::Unauthorized)
  end

  it "raises Forbidden for a 403 without refreshing the token" do
    stub_jumpseller_api(:get, "orders", status: 403)
    refresh = stub_jumpseller_token(grant_type: "refresh_token")

    expect { client.get("orders") }.to raise_error(Jumpseller::ApiClient::Forbidden)
    expect(refresh).not_to have_been_requested
  end

  it "raises BadRequest for a 400" do
    stub_jumpseller_api(:post, "jsapps", status: 400, response: { errors: [ "Url is invalid" ] })

    expect { client.post("jsapps", app: {}) }.to raise_error(Jumpseller::ApiClient::BadRequest) { |error| expect(error.body).to eq("errors" => [ "Url is invalid" ]) }
  end

  it "wraps network failures" do
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/orders.json").to_timeout

    expect { client.get("orders") }.to raise_error(Jumpseller::ApiClient::Error, /orders failed/)
  end

  it "raises QuotaExceeded at once when an endpoint's own quota is used up" do
    stub = stub_jumpseller_api(:get, "orders/search", status: 429, response: { status: 429, error: "Too Many Requests" }, query: { "query" => "Ana" })

    expect { client.get("orders/search", query: "Ana") }.to raise_error(described_class::QuotaExceeded)
    expect(stub).to have_been_requested.once
    expect(client).not_to have_received(:sleep)
  end

  it "retries requests the per-second or per-minute throttle rejects, then gives up" do
    stub = stub_jumpseller_api(:get, "products", status: 429, response: { message: "Rate Limit Exceeded." })

    expect { client.get("products") }.to raise_error(Jumpseller::ApiClient::RateLimited)
    expect(stub).to have_been_requested.times(Jumpseller::ApiClient::MAX_RATE_LIMIT_RETRIES + 1)
  end

  it "retries a 429 page from Jumpseller's proxy, even on an endpoint with a quota" do
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/orders/search.json").to_return(
      { status: 429, body: "<html><body>429 Too Many Requests</body></html>", headers: { "Content-Type" => "text/html" } },
      { status: 200, body: { count: 0, orders: [] }.to_json, headers: { "Content-Type" => "application/json" } }
    )

    expect(client.get("orders/search")).to eq("count" => 0, "orders" => [])
  end

  it "retries a 429 without markers on an endpoint that has no quota of its own" do
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/products.json").to_return(
      { status: 429, body: "", headers: {} },
      { status: 200, body: "[]", headers: { "Content-Type" => "application/json" } }
    )

    expect(client.get("products")).to eq([])
  end

  it "recognises the throttle by its headers too" do
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/products.json").to_return(
      { status: 429, headers: { "Jumpseller-PerMinuteRateLimit-Remaining" => "-1" } },
      { status: 200, body: "[]", headers: { "Content-Type" => "application/json" } }
    )

    expect(client.get("products")).to eq([])
  end

  it "slows down when the per-second budget is used up" do
    stub_request(:get, "#{JumpsellerHelpers::API_URL}/products.json")
      .to_return(status: 200, body: "[]", headers: { "Content-Type" => "application/json", "Jumpseller-PerSecondRateLimit-Remaining" => "0" })

    client.get("products")

    expect(client).to have_received(:sleep).with(1)
  end

  it "maps error statuses to error classes" do
    stub_jumpseller_api(:get, "products/1", status: 404, response: { message: "Product not found" })
    stub_jumpseller_api(:get, "orders", status: 402)

    expect { client.get("products/1") }.to raise_error(Jumpseller::ApiClient::NotFound) { |error| expect(error.status).to eq(404) }
    expect { client.get("orders") }.to raise_error(Jumpseller::ApiClient::PaymentRequired)
  end

  it "walks every page" do
    first_page = Array.new(100) { |i| { "product" => { "id" => i } } }
    stub_jumpseller_api(:get, "products", query: { "page" => "1", "limit" => "100" }, response: first_page)
    stub_jumpseller_api(:get, "products", query: { "page" => "2", "limit" => "100" }, response: [ { "product" => { "id" => 100 } } ])

    expect(client.each_page("products").count).to eq(101)
  end
end
