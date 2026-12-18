class WebhookDelivery < ApplicationRecord
  KEPT_PAYLOADS = 10

  belongs_to :store

  scope :recent, -> { order(created_at: :desc, id: :desc).limit(KEPT_PAYLOADS) }

  def self.forget_old_payloads(store)
    kept_ids = store.webhook_deliveries.recent.pluck(:id)
    store.webhook_deliveries.where.not(id: kept_ids).where.not(processed_at: nil).where.not(payload: nil).update_all(payload: nil)
  end

  def processed?
    processed_at.present?
  end

  def failed?
    failed_at.present?
  end

  def status
    if processed? then "processed"
    elsif failed? then "failed"
    elsif error.present? then "retrying"
    else "queued"
    end
  end
end
