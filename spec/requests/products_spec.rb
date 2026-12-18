require "rails_helper"

RSpec.describe "Products" do
  def page_props
    JSON.parse(Nokogiri::HTML(response.body).at_css("#app")["data-props"])
  end

  describe "GET /products" do
    it "sends visitors without a session through OAuth" do
      get products_path(store_id: 1234)

      expect_login_redirect
    end

    it "lists one page of products with only the fields the page needs" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "products", response: jumpseller_fixture("products"), query: { "page" => "1", "limit" => "50", "fields" => ProductProps::FIELDS })

      get products_path(store_id: 1234)

      expect(response).to have_http_status(:ok)
      expect(page_props).to include("page" => 1, "hasNextPage" => false)
      expect(page_props["products"].first).to eq(
        "id" => 1001, "name" => "Linen Shirt", "sku" => "LINEN-001", "price" => 39.9, "currency" => "USD",
        "stock" => 12, "stockUnlimited" => false, "status" => "available", "hasVariants" => false, "variants" => []
      )
      expect(page_props["products"].last).to include("id" => 1003, "hasVariants" => true)
      expect(page_props["products"].last["variants"].first).to eq(
        "id" => 2001, "label" => "40", "sku" => "SNEAKER-40", "price" => 59.0, "stock" => 4, "stockUnlimited" => false
      )
      expect(response.body).not_to include("product_option_value_id")
    end

    it "searches the products' names, SKUs and variant SKUs" do
      sign_in_through_jumpseller(store_id: 1234)
      search = stub_jumpseller_api(:get, "products/search", response: jumpseller_fixture("products").first(1),
        query: { "query" => "linen shirt", "page" => "1", "limit" => "50", "fields" => "#{ProductProps::FIELDS},variants_sku" })

      get products_path(store_id: 1234, query: "  linen   shirt ")

      expect(search).to have_been_requested
      expect(ProductProps::FIELDS.split(",")).to include("name", "sku", "variants")
      expect(page_props).to include("query" => "linen shirt", "hasNextPage" => false)
      expect(page_props["products"].map { |product| product["id"] }).to eq([ 1001 ])
    end

    it "passes the store's admin URL, which the page links each product to" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "products", response: [], query: { "page" => "1" })

      get products_path(store_id: 1234)

      expect(page_props["adminUrl"]).to eq("https://demostore.jumpseller.com/admin")
    end

    it "keeps the admin's locale for links on later pages" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "products", response: [], query: { "page" => "1" })
      stub_jumpseller_api(:get, "orders", response: [], query: { "page" => "1" })

      get orders_path(store_id: 1234, locale: "pt")
      get products_path(store_id: 1234)

      expect(page_props["adminUrl"]).to eq("https://demostore.jumpseller.com/admin/pt")
    end

    it "keeps the locale of the first page Jumpseller opens, through the login" do
      stub_jumpseller_api(:get, "products", response: [], query: { "page" => "1" })

      get products_path(store_id: 1234, locale: "br")
      sign_in_through_jumpseller(store_id: 1234, start_path: response.location)
      get response.location
      get products_path(store_id: 1234)

      expect(page_props["adminUrl"]).to eq("https://demostore.jumpseller.com/admin/br")
    end

    it "ignores a locale the admin has no pages in" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "products", response: [], query: { "page" => "1" })

      get products_path(store_id: 1234, locale: "pl")

      expect(page_props["adminUrl"]).to eq("https://demostore.jumpseller.com/admin")
    end

    it "lists every product when the search is blank" do
      sign_in_through_jumpseller(store_id: 1234)
      list = stub_jumpseller_api(:get, "products", response: [], query: { "page" => "1" })

      get products_path(store_id: 1234, query: "   ")

      expect(list).to have_been_requested
      expect(page_props["query"]).to be_nil
    end

    it "asks Jumpseller for the requested page and offers the next one when the page is full" do
      sign_in_through_jumpseller(store_id: 1234)
      full_page = Array.new(50) { jumpseller_fixture("products").first }
      stub_jumpseller_api(:get, "products", response: full_page, query: { "page" => "3", "limit" => "50" })

      get products_path(store_id: 1234, page: 3)

      expect(page_props).to include("page" => 3, "hasNextPage" => true)
    end

    it "falls back to the first page when the page number is not a positive integer" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "products", response: [], query: { "page" => "1" })

      get products_path(store_id: 1234, page: "-2")

      expect(page_props).to include("page" => 1, "products" => [], "hasNextPage" => false)
    end

    it "explains a missing scope" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "products", status: 403, query: { "page" => "1" })

      get products_path(store_id: 1234)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "PUT /products/:id" do
    let(:product_url) { "#{JumpsellerHelpers::API_URL}/products/1001.json" }

    it "answers 401 to a JSON request without a login, so apiFetch reloads and logs in" do
      put product_path(1001, store_id: 1234), params: { product: { price: "45.5" } }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "updates the price and stock in Jumpseller and returns the product" do
      sign_in_through_jumpseller(store_id: 1234)
      updated = jumpseller_fixture("product").deep_merge("product" => { "price" => 45.5, "stock" => 3 })
      stub_jumpseller_api(:put, "products/1001", response: updated)

      put product_path(1001, store_id: 1234), params: { product: { price: "45.5", stock: "3", stock_unlimited: false, name: "Renamed" } }, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["product"]).to include("id" => 1001, "price" => 45.5, "stock" => 3, "stockUnlimited" => false)
      expect(a_request(:put, product_url).with(body: { product: { price: 45.5, stock: 3, stock_unlimited: false } })).to have_been_made
    end

    it "turns on unlimited stock without sending a stock number" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:put, "products/1001", response: jumpseller_fixture("product").deep_merge("product" => { "stock_unlimited" => true }))

      put product_path(1001, store_id: 1234), params: { product: { price: 39.9, stock_unlimited: true } }, as: :json

      expect(response.parsed_body["product"]).to include("stockUnlimited" => true)
      expect(a_request(:put, product_url).with(body: { product: { price: 39.9, stock_unlimited: true } })).to have_been_made
    end

    it "rejects a price that is not a number without calling Jumpseller" do
      sign_in_through_jumpseller(store_id: 1234)

      put product_path(1001, store_id: 1234), params: { product: { price: "cheap" } }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq("Price must be a number of 0 or more.")
      expect(a_request(:put, product_url)).not_to have_been_made
    end

    it "rejects negative or fractional stock without calling Jumpseller" do
      sign_in_through_jumpseller(store_id: 1234)

      put product_path(1001, store_id: 1234), params: { product: { price: "10", stock: "-1" } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq("Stock must be a whole number of 0 or more.")

      put product_path(1001, store_id: 1234), params: { product: { stock: 1.5 } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)

      expect(a_request(:put, product_url)).not_to have_been_made
    end

    it "shows Jumpseller's message when it rejects the values" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:put, "products/1001", status: 400, response: { message: "Stock cannot be negative." })

      put product_path(1001, store_id: 1234), params: { product: { stock: "5" } }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq("Stock cannot be negative.")
    end

    it "shows Jumpseller's message when it can't save the product, which it answers with a 404" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:put, "products/1001", status: 404, response: { message: "Could not save Product. Error: Price must be greater than 0" })

      put product_path(1001, store_id: 1234), params: { product: { price: "0" } }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq("Could not save Product. Error: Price must be greater than 0")
    end

    it "unescapes the HTML entities in Jumpseller's messages" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:put, "products/1001", status: 404, response: { message: "Could not save Product. Error: Name can&#39;t be blank" })

      put product_path(1001, store_id: 1234), params: { product: { price: "10" } }, as: :json

      expect(response.parsed_body["error"]).to eq("Could not save Product. Error: Name can't be blank")
    end

    it "answers 404 for an id that is not a Jumpseller id, without calling Jumpseller" do
      sign_in_through_jumpseller(store_id: 1234)

      put "/products/abc?store_id=1234", params: { product: { price: "10" } }, as: :json

      expect(response).to have_http_status(:not_found)
      expect(a_request(:put, /products/)).not_to have_been_made
    end

    it "answers JSON when the product no longer exists" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:put, "products/1001", status: 404, response: { message: "Product not found!" })

      put product_path(1001, store_id: 1234), params: { product: { price: "10" } }, as: :json

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body["error"]).to be_present
    end
  end
end
