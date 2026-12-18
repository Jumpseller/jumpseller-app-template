class ProductUpdatedHandler < WebhookHandler
  def call
    product = payload.fetch("product", payload)
    Rails.logger.info("[webhooks] store #{store.code} updated product #{product['id']} (#{product['name']})")
  end
end
