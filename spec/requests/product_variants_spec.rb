require "rails_helper"

RSpec.describe "Product variants" do
  let(:variant_url) { "#{JumpsellerHelpers::API_URL}/products/1003/variants/2001.json" }

  def update_variant(variant)
    put product_variant_path(1003, 2001, store_id: 1234), params: { variant: variant }, as: :json
  end

  it "answers 401 without a login" do
    update_variant(price: "10")

    expect(response).to have_http_status(:unauthorized)
  end

  it "saves the variant in Jumpseller and answers it with the product Jumpseller recalculated" do
    sign_in_through_jumpseller(store_id: 1234)
    product = jumpseller_fixture("products").last["product"]
    saved = product["variants"].first.merge("price" => 49.0, "stock" => 7)
    stub_jumpseller_api(:put, "products/1003/variants/2001", response: { variant: saved })
    stub_jumpseller_api(:get, "products/1003", query: { "fields" => ProductProps::FIELDS },
      response: { product: product.merge("price" => 49.0, "stock" => 7, "variants" => [ saved, product["variants"].last ]) })

    update_variant(price: "49", stock: "7", stock_unlimited: false)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body["variant"]).to eq(
      "id" => 2001, "label" => "40", "sku" => "SNEAKER-40", "price" => 49.0, "stock" => 7, "stockUnlimited" => false
    )
    expect(response.parsed_body["product"]).to include("id" => 1003, "price" => 49.0, "stock" => 7)
    expect(response.parsed_body["product"]["variants"].first).to include("id" => 2001, "price" => 49.0)
    expect(a_request(:put, variant_url).with(body: { variant: { price: 49.0, stock: 7, stock_unlimited: false } }.to_json)).to have_been_made
  end

  it "keeps the saved variant when Jumpseller's re-read still returns the old one" do
    sign_in_through_jumpseller(store_id: 1234)
    product = jumpseller_fixture("products").last["product"]
    saved = product["variants"].first.merge("price" => 49.0)
    stub_jumpseller_api(:put, "products/1003/variants/2001", response: { variant: saved })
    stub_jumpseller_api(:get, "products/1003", query: { "fields" => ProductProps::FIELDS }, response: { product: product })

    update_variant(price: "49")

    expect(response.parsed_body["product"]["variants"].first).to include("id" => 2001, "price" => 49.0)
    expect(response.parsed_body["product"]["variants"].last).to include("id" => 2002, "price" => 59.0)
  end

  it "passes on only the fields the request sends" do
    sign_in_through_jumpseller(store_id: 1234)
    product = jumpseller_fixture("products").last["product"]
    stub_jumpseller_api(:put, "products/1003/variants/2001", response: { variant: product["variants"].first })
    stub_jumpseller_api(:get, "products/1003", query: { "fields" => ProductProps::FIELDS }, response: { product: product })

    update_variant(price: "59")

    expect(a_request(:put, variant_url).with(body: { variant: { price: 59.0 } }.to_json)).to have_been_made
  end

  it "still answers the saved variant when reading the product again fails" do
    sign_in_through_jumpseller(store_id: 1234)
    variant = jumpseller_fixture("products").last["product"]["variants"].first
    stub_jumpseller_api(:put, "products/1003/variants/2001", response: { variant: variant })
    stub_jumpseller_api(:get, "products/1003", query: { "fields" => ProductProps::FIELDS }, status: 503)

    update_variant(price: "59")

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("variant" => { "id" => 2001, "label" => "40", "sku" => "SNEAKER-40", "price" => 59.0, "stock" => 4, "stockUnlimited" => false })
  end

  it "refuses a negative stock without calling Jumpseller" do
    sign_in_through_jumpseller(store_id: 1234)

    update_variant(stock: "-1")

    expect(response).to have_http_status(:unprocessable_content)
    expect(a_request(:put, variant_url)).not_to have_been_made
  end

  it "shows Jumpseller's message when it can't save the variant" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:put, "products/1003/variants/2001", status: 404, response: { message: "Could not save Product Variant: Invalid Encoding." })

    update_variant(price: "49")

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to eq("Could not save Product Variant: Invalid Encoding.")
  end

  it "answers JSON 404 when the variant no longer exists" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:put, "products/1003/variants/2001", status: 404, response: { message: "Product Variant not found." })

    update_variant(price: "49")

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body["error"]).to be_present
  end
end
