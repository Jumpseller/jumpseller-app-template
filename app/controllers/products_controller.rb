class ProductsController < ApplicationController
  include ProductProps
  include PriceAndStockEditing

  PER_PAGE = 50
  SEARCH_FIELDS = "#{ProductProps::FIELDS},variants_sku".freeze

  def index
    page = current_page
    query = search_query
    products = if query
      current_store.api.get("products/search", query: query, page: page, limit: PER_PAGE, fields: SEARCH_FIELDS)
    else
      current_store.api.get("products", page: page, limit: PER_PAGE, fields: ProductProps::FIELDS)
    end

    render_page("Products", {
      products: products.map { |item| product_props(item["product"]) },
      query: query,
      adminUrl: admin_url,
      page: page,
      hasNextPage: products.size == PER_PAGE
    })
  end

  def update
    update_price_and_stock(:product) do |changes|
      updated = current_store.api.put("products/#{params[:id]}", product: changes)
      { product: product_props(updated["product"]) }
    end
  end
end
