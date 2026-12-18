class HomeController < ApplicationController
  def index
    store_info = current_store.sync_store_info!

    render_page("Home", {
      store: store_info.slice("name", "code", "url", "email", "country", "currency", "timezone", "subscription_plan"),
      scopes: current_store.scopes.to_s.split,
      handledEvents: WebhookHandler.events,
      webhooks: current_store.webhooks.order(:event).map { |webhook| { event: webhook.event, registered: webhook.jumpseller_hook_id.present? } },
      deliveries: current_store.webhook_deliveries.recent.select(*WebhookDelivery.column_names.without("payload"), "payload IS NOT NULL AS has_payload").map do |delivery|
        { id: delivery.id, event: delivery.event, receivedAt: delivery.created_at.iso8601, status: delivery.status, hasPayload: ActiveModel::Type::Boolean.new.cast(delivery.has_payload) }
      end
    })
  end
end
