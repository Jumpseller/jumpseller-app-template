class WebhooksController < ActionController::API
  wrap_parameters false

  def probe
    head :ok
  end

  def create
    store_code = request.headers["Jumpseller-Store-Code"]
    return head :unauthorized if store_code.blank?

    store = Store.installed.where(code: store_code).order(authorized_at: :desc).first
    event = request.headers["Jumpseller-Event"].to_s
    return head :unauthorized unless store && signed_by?(store, event)

    payload = JSON.parse(request.raw_post)
    return head :bad_request unless payload.is_a?(Hash)

    delivery = store.webhook_deliveries.create!(
      delivery_id: request.headers["Jumpseller-Delivery-Id"],
      event: event,
      payload: payload
    )
    enqueue(delivery)
    head :ok unless performed?
  rescue ActiveRecord::RecordNotUnique
    head :ok
  rescue JSON::ParserError
    head :bad_request
  end

  private

  def enqueue(delivery)
    job = ProcessWebhookJob.perform_later(delivery)
    return if job

    delivery.destroy
    head :service_unavailable
  rescue StandardError
    delivery.destroy
    raise
  end

  def signed_by?(store, event)
    Jumpseller::WebhookSignature.valid_delivery?(
      raw_body: request.raw_post,
      timestamp: request.headers["Jumpseller-Timestamp"],
      delivery_id: request.headers["Jumpseller-Delivery-Id"],
      signature: request.headers["Jumpseller-Signature"],
      secrets: [ store.webhooks.find_by(event: event)&.token, store.hooks_token ]
    )
  end
end
