class PurgeWebhookDeliveriesJob < ApplicationJob
  RETENTION = 30.days

  queue_as :default

  def perform
    WebhookDelivery.where(created_at: ...RETENTION.ago).in_batches(of: 1000).delete_all
  end
end
