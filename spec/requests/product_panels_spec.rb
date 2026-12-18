require "rails_helper"

RSpec.describe "Product panel" do
  def page_props
    JSON.parse(Nokogiri::HTML(response.body).at_css("#app")["data-props"])
  end

  it "sends visitors without a session through OAuth, remembering the product" do
    get product_panel_path(store_id: 1234, product_id: 1001)

    expect_login_redirect
    expect(Rack::Utils.parse_query(URI.parse(response.location).query)["return_to"]).to eq("/product_panel?product_id=1001&store_id=1234")
  end

  it "shows the product Jumpseller opened the panel for" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "products/1001", response: jumpseller_fixture("product"))

    get product_panel_path(store_id: 1234, locale: "en", product_id: 1001)

    expect(response).to have_http_status(:ok)
    expect(page_props["product"]).to eq(
      "id" => 1001, "name" => "Linen Shirt", "sku" => "LINEN-001", "price" => 39.9, "currency" => "USD",
      "stock" => 12, "stockUnlimited" => false, "status" => "available", "hasVariants" => false, "variants" => [],
      "type" => "physical", "brand" => "Demo Brand", "categories" => [ "Shirts" ],
      "imageUrl" => "https://images.jumpseller.com/store/demostore/9001/linen-shirt.jpg", "variantCount" => 0
    )
    expect(response.body).not_to include("cost_per_item")
  end

  it "includes the variants of a product that has them" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "products/1003", response: jumpseller_fixture("products").last)

    get product_panel_path(store_id: 1234, product_id: 1003)

    expect(page_props["product"]).to include("hasVariants" => true, "variantCount" => 2)
    expect(page_props["product"]["variants"].pluck("label")).to eq(%w[40 41])
  end

  it "explains that it needs a product when opened without one" do
    sign_in_through_jumpseller(store_id: 1234)

    get product_panel_path(store_id: 1234)

    expect(response).to have_http_status(:ok)
    expect(page_props).to eq("product" => nil, "severalSelected" => false)
  end

  it "explains that it handles one product when the merchant selected several" do
    sign_in_through_jumpseller(store_id: 1234)

    get product_panel_path(store_id: 1234, cache_key: "selection-abc123")

    expect(page_props).to eq("product" => nil, "severalSelected" => true)
  end

  it "doesn't send a product_id that isn't an integer to Jumpseller" do
    sign_in_through_jumpseller(store_id: 1234)

    get product_panel_path(store_id: 1234, product_id: "1/../../orders")

    expect(response).to have_http_status(:ok)
    expect(page_props["product"]).to be_nil
    expect(a_request(:get, /products/)).not_to have_been_made
  end

  it "shows a not found page when the product doesn't exist in this store" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "products/999", status: 404, response: { message: "Product not found!" })

    get product_panel_path(store_id: 1234, product_id: 999)

    expect(response).to have_http_status(:not_found)
    expect(page_props["title"]).to eq("Not found")
  end
end
