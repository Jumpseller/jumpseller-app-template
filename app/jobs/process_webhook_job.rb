class ProcessWebhookJob < ApplicationJob
  RETRY_DELAYS = [ 1.minute, 5.minutes, 30.minutes, 2.hours, 6.hours ].freeze

  queue_as :default
  limits_concurrency to: 1, key: ->(delivery) { delivery }, duration: 15.minutes

  retry_on StandardError, attempts: RETRY_DELAYS.size + 1, wait: ->(executions) { RETRY_DELAYS.fetch(executions - 1) } do |job, error|
    job.give_up(error)
  end
  discard_on(Jumpseller::ApiClient::Forbidden) { |job, error| job.give_up(error) }
  discard_on ActiveJob::DeserializationError

  def perform(delivery)
    return if delivery.processed? || delivery.failed? || !delivery.store.installed?

    handle(delivery)
    forget_old_payloads(delivery.store)
  end

  def give_up(error)
    arguments.first.update_columns(failed_at: Time.current, error: "#{error.class}: #{error.message}")
  end

  private

  def handle(delivery)
    WebhookHandler.for(delivery.event)&.new(delivery.store, delivery.payload)&.call
    delivery.update!(processed_at: Time.current, error: nil)
  rescue StandardError => e
    delivery.update_columns(error: "#{e.class}: #{e.message}")
    raise
  end

  def forget_old_payloads(store)
    WebhookDelivery.forget_old_payloads(store)
  rescue StandardError => e
    Rails.logger.warn("[webhooks] couldn't clear old payloads of store #{store.code}: #{e.class}: #{e.message}")
  end
end
