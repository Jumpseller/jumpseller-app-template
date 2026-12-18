require "rails_helper"

RSpec.describe "Orders page" do
  def page_props
    JSON.parse(Nokogiri::HTML(response.body).at_css("#app")["data-props"])
  end

  it "sends visitors without a session through OAuth" do
    get orders_path(store_id: 1234)

    expect_login_redirect
  end

  it "lists the first page of orders" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders", response: jumpseller_fixture("orders"), query: { "page" => "1", "limit" => "50" })

    get orders_path(store_id: 1234)

    expect(response).to have_http_status(:ok)
    expect(page_props).to include("page" => 1, "hasNextPage" => false, "status" => nil)
    expect(page_props["orders"].first).to eq(
      "id" => 1042, "createdAt" => "2026-12-10T14:32:05Z", "customer" => "Ana Pérez",
      "status" => "Paid", "total" => 25980.0, "currency" => "CLP"
    )
    expect(response.body).not_to include("ana.perez@example.com")
  end

  it "asks Jumpseller only for the fields the page shows" do
    sign_in_through_jumpseller(store_id: 1234)
    orders = stub_jumpseller_api(:get, "orders", response: [], query: { "fields" => "id,created_at,status,total,currency,customer" })

    get orders_path(store_id: 1234)

    expect(orders).to have_been_requested
  end

  it "shows the requested page and whether another one follows" do
    sign_in_through_jumpseller(store_id: 1234)
    order = jumpseller_fixture("orders").first
    stub_jumpseller_api(:get, "orders", response: Array.new(50) { order }, query: { "page" => "2" })

    get orders_path(store_id: 1234, page: 2)

    expect(page_props).to include("page" => 2, "hasNextPage" => true)
    expect(page_props["orders"].size).to eq(50)
  end

  it "starts at the first page when the page number is not a positive number" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders", response: [], query: { "page" => "1" })

    [ "0", "-3", "abc" ].each do |page|
      get orders_path(store_id: 1234, page: page)

      expect(page_props["page"]).to eq(1)
    end
  end

  it "filters by a known status" do
    sign_in_through_jumpseller(store_id: 1234)
    paid_orders = stub_jumpseller_api(:get, "orders", response: jumpseller_fixture("orders").first(1), query: { "status_filters" => "paid" })

    get orders_path(store_id: 1234, status: "paid")

    expect(paid_orders).to have_been_requested
    expect(page_props["status"]).to eq("paid")
  end

  it "ignores an unknown status and lists every order" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders", response: jumpseller_fixture("orders"), query: { "page" => "1" })

    get orders_path(store_id: 1234, status: "paid,canceled")

    expect(a_request(:get, "#{JumpsellerHelpers::API_URL}/orders.json").with(query: hash_excluding("status_filters"))).to have_been_made
    expect(page_props["status"]).to be_nil
  end

  it "searches orders, keeping the status filter, and pages with the total count" do
    sign_in_through_jumpseller(store_id: 1234)
    order = jumpseller_fixture("orders").first["order"]
    search = stub_jumpseller_api(:get, "orders/search", response: { count: 51, orders: [ order ] },
      query: { "query" => "ana@example.com", "status_filters" => "paid", "fields" => OrdersController::FIELDS, "page" => "1", "limit" => "50" })

    get orders_path(store_id: 1234, query: "ana@example.com", status: "paid")

    expect(search).to have_been_requested
    expect(page_props).to include("query" => "ana@example.com", "status" => "paid", "hasNextPage" => true)
    expect(page_props["orders"].first).to include("id" => 1042, "customer" => "Ana Pérez")
  end

  it "shows an empty list when nothing matches, which Jumpseller answers without an orders key" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders/search", response: { count: 0 }, query: { "query" => "etst" })

    get orders_path(store_id: 1234, query: "etst")

    expect(response).to have_http_status(:ok)
    expect(page_props).to include("orders" => [], "query" => "etst")
  end

  it "passes the store's admin URL, which the page links each order to" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders", response: [], query: { "page" => "1" })

    get orders_path(store_id: 1234)

    expect(page_props["adminUrl"]).to eq("https://demostore.jumpseller.com/admin")
  end

  it "says there is no next page on the last page of a search" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders/search", response: { count: 51, orders: [] }, query: { "page" => "2" })

    get orders_path(store_id: 1234, query: "Ana", page: 2)

    expect(page_props).to include("page" => 2, "hasNextPage" => false)
  end

  it "lists every order for a search shorter than three characters, which Jumpseller ignores, and says so" do
    sign_in_through_jumpseller(store_id: 1234)
    list = stub_jumpseller_api(:get, "orders", response: [], query: { "page" => "1" })

    get orders_path(store_id: 1234, query: "#42")

    expect(list).to have_been_requested
    expect(page_props).to include("query" => nil, "shortQuery" => "42")
  end

  it "searches an order number copied with its #" do
    sign_in_through_jumpseller(store_id: 1234)
    search = stub_jumpseller_api(:get, "orders/search", response: { count: 0, orders: [] }, query: { "query" => "1042" })

    get orders_path(store_id: 1234, query: "#1042")

    expect(search).to have_been_requested
    expect(page_props).to include("query" => "1042", "shortQuery" => nil)
  end

  it "explains the hourly search limit at once instead of retrying or failing" do
    sign_in_through_jumpseller(store_id: 1234)
    allow_any_instance_of(Jumpseller::ApiClient).to receive(:sleep)
    search = stub_jumpseller_api(:get, "orders/search", status: 429, response: { status: 429, error: "Too Many Requests" }, query: { "query" => "Ana" })

    get orders_path(store_id: 1234, query: "Ana")

    expect(search).to have_been_requested.once
    expect(response).to have_http_status(:ok)
    expect(page_props).to include("searchLimited" => true, "orders" => [], "query" => "Ana")
  end

  it "retries a search the per-second throttle rejects instead of reporting the hourly limit" do
    sign_in_through_jumpseller(store_id: 1234)
    allow_any_instance_of(Jumpseller::ApiClient).to receive(:sleep)
    stub_request(:get, %r{/v1/orders/search\.json}).to_return(
      { status: 429, body: { message: "Rate Limit Exceeded." }.to_json, headers: { "Content-Type" => "application/json" } },
      { status: 200, body: { count: 0, orders: [] }.to_json, headers: { "Content-Type" => "application/json" } }
    )

    get orders_path(store_id: 1234, query: "Ana")

    expect(response).to have_http_status(:ok)
    expect(page_props).not_to have_key("searchLimited")
  end

  it "still shows the error page when listing orders is rate limited" do
    sign_in_through_jumpseller(store_id: 1234)
    allow_any_instance_of(Jumpseller::ApiClient).to receive(:sleep)
    stub_jumpseller_api(:get, "orders", status: 429, response: { message: "Rate Limit Exceeded." }, query: { "page" => "1" })

    get orders_path(store_id: 1234)

    expect(response).to have_http_status(:bad_gateway)
  end

  it "shows an empty list" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders", response: [], query: { "page" => "1" })

    get orders_path(store_id: 1234)

    expect(page_props).to include("orders" => [], "hasNextPage" => false)
  end

  it "explains a missing read_orders scope" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "orders", status: 403, query: { "page" => "1" })

    get orders_path(store_id: 1234)

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("JUMPSELLER_SCOPES")
  end
end
