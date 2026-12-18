class OrderPaidHandler < WebhookHandler
  def call
    order = payload.fetch("order", payload)
    Rails.logger.info("[webhooks] store #{store.code} order #{order['id']} paid: #{order['total']} #{order['currency']}")
  end
end
