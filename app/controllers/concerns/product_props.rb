module ProductProps
  FIELDS = "id,name,sku,price,currency,stock,stock_unlimited,status,variants".freeze
  JUMPSELLER_ID = /\A\d+\z/

  private

  def product_props(product)
    {
      id: product["id"],
      name: product["name"],
      sku: product["sku"],
      price: product["price"],
      currency: product["currency"],
      stock: product["stock"],
      stockUnlimited: product["stock_unlimited"],
      status: product["status"],
      hasVariants: product["variants"].present?,
      variants: Array(product["variants"]).map { |variant| variant_props(variant) }
    }
  end

  def variant_props(variant)
    {
      id: variant["id"],
      label: Array(variant["options"]).pluck("value").compact_blank.join(" / ").presence || "Variant #{variant['id']}",
      sku: variant["sku"],
      price: variant["price"],
      stock: variant["stock"],
      stockUnlimited: variant["stock_unlimited"]
    }
  end

  def jumpseller_id?(value)
    value.is_a?(String) && value.match?(JUMPSELLER_ID)
  end
end
