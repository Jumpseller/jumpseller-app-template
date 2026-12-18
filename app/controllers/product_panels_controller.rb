class ProductPanelsController < ApplicationController
  include ProductProps

  def show
    product_id = params[:product_id]
    unless jumpseller_id?(product_id)
      return render_page("ProductPanel", { product: nil, severalSelected: params[:cache_key].present? })
    end

    product = current_store.api.get("products/#{product_id}")["product"]
    render_page("ProductPanel", { product: product_props(product).merge(panel_details(product)) })
  end

  private

  def panel_details(product)
    {
      type: product["type"],
      brand: product["brand"],
      categories: Array(product["categories"]).pluck("name"),
      imageUrl: Array(product["images"]).first&.dig("url"),
      variantCount: Array(product["variants"]).size
    }
  end
end
