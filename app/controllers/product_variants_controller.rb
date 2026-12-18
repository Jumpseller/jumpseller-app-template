class ProductVariantsController < ApplicationController
  include ProductProps
  include PriceAndStockEditing

  def update
    update_price_and_stock(:variant) do |changes|
      updated = current_store.api.put("products/#{params[:product_id]}/variants/#{params[:id]}", variant: changes)
      variant = variant_props(updated["variant"])
      { variant: variant, product: recalculated_product&.then { |product| with_variant(product, variant) } }.compact
    end
  end

  private

  def with_variant(product, variant)
    product.merge(variants: product[:variants].map { |current| current[:id] == variant[:id] ? variant : current })
  end

  def recalculated_product
    product_props(current_store.api.get("products/#{params[:product_id]}", fields: ProductProps::FIELDS)["product"])
  rescue Jumpseller::ApiClient::Error => error
    Rails.logger.warn("[api] variant saved, but reading the product again failed: #{error.message}")
    nil
  end
end
