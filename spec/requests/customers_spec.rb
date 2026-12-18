require "rails_helper"

RSpec.describe "Customers page" do
  def page_props
    JSON.parse(Nokogiri::HTML(response.body).at_css("#app")["data-props"])
  end

  it "sends visitors without a session through OAuth" do
    get customers_path(store_id: 1234)

    expect_login_redirect
  end

  it "lists the first page of customers" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "customers", response: jumpseller_fixture("customers"), query: { "page" => "1", "limit" => "50" })

    get customers_path(store_id: 1234)

    expect(response).to have_http_status(:ok)
    expect(page_props).to include("page" => 1, "hasNextPage" => false)
    expect(page_props["customers"]).to eq([
      { "id" => 301, "name" => "Ana Pérez", "email" => "ana.perez@example.com", "status" => "approved" },
      { "id" => 302, "name" => "Luis Soto", "email" => "luis.soto@example.com", "status" => "pending" }
    ])
    expect(response.body).not_to include("Avenida Providencia")
  end

  it "shows the requested page and whether another one follows" do
    sign_in_through_jumpseller(store_id: 1234)
    customer = jumpseller_fixture("customers").first
    stub_jumpseller_api(:get, "customers", response: Array.new(50) { customer }, query: { "page" => "3" })

    get customers_path(store_id: 1234, page: 3)

    expect(page_props).to include("page" => 3, "hasNextPage" => true)
  end

  it "starts at the first page when the page number is not a positive number" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "customers", response: [], query: { "page" => "1" })

    get customers_path(store_id: 1234, page: "-1")

    expect(page_props["page"]).to eq(1)
  end

  it "caps the page number instead of sending a huge one to Jumpseller" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "customers", response: [], query: { "page" => "10000" })

    get customers_path(store_id: 1234, page: "99999999999999999999")

    expect(page_props["page"]).to eq(10_000)
  end

  it "searches customers and pages with the total count" do
    sign_in_through_jumpseller(store_id: 1234)
    customer = jumpseller_fixture("customers").first["customer"]
    search = stub_jumpseller_api(:get, "customers/search", response: { count: 1, customers: [ customer ] },
      query: { "query" => "ana.perez@example.com", "page" => "1", "limit" => "50" })

    get customers_path(store_id: 1234, query: "ana.perez@example.com")

    expect(search).to have_been_requested
    expect(page_props).to include("query" => "ana.perez@example.com", "hasNextPage" => false)
    expect(page_props["customers"]).to eq([ { "id" => 301, "name" => "Ana Pérez", "email" => "ana.perez@example.com", "status" => "approved" } ])
  end

  it "shows an empty list when nothing matches, which Jumpseller answers without a customers key" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "customers/search", response: { count: 0 }, query: { "query" => "etst" })

    get customers_path(store_id: 1234, query: "etst")

    expect(response).to have_http_status(:ok)
    expect(page_props).to include("customers" => [], "query" => "etst", "hasNextPage" => false)
  end

  it "cuts a very long search to 100 characters" do
    sign_in_through_jumpseller(store_id: 1234)
    search = stub_jumpseller_api(:get, "customers/search", response: { count: 0, customers: [] }, query: { "query" => "a" * 100 })

    get customers_path(store_id: 1234, query: "a" * 500)

    expect(search).to have_been_requested
  end

  it "shows an empty list" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "customers", response: [], query: { "page" => "1" })

    get customers_path(store_id: 1234)

    expect(page_props).to include("customers" => [], "hasNextPage" => false)
  end

  it "explains a missing read_customers scope" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "customers", status: 403, query: { "page" => "1" })

    get customers_path(store_id: 1234)

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("JUMPSELLER_SCOPES")
  end
end
