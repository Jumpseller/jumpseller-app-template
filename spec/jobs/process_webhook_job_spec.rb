require "rails_helper"

RSpec.describe ProcessWebhookJob do
  it "runs the event's handler and marks the delivery processed" do
    delivery = create(:webhook_delivery, event: "product_updated")
    allow(Rails.logger).to receive(:info)

    described_class.perform_now(delivery)

    expect(delivery.reload).to have_attributes(status: "processed", error: nil)
    expect(delivery.payload).to be_present
    expect(Rails.logger).to have_received(:info).with(/updated product 1001 \(Blue T-Shirt\)/)
  end

  it "keeps only the payloads of the store's last 10 deliveries, and of unprocessed ones" do
    store = create(:store)
    old_processed = travel_to(2.hours.ago) { create(:webhook_delivery, store: store, processed_at: Time.current) }
    old_unprocessed = travel_to(2.hours.ago) { create(:webhook_delivery, store: store) }
    other_store = travel_to(2.hours.ago) { create(:webhook_delivery, processed_at: Time.current) }
    recent = create_list(:webhook_delivery, 9, store: store, processed_at: Time.current)
    delivery = create(:webhook_delivery, store: store)

    described_class.perform_now(delivery)

    expect(old_processed.reload.payload).to be_nil
    expect(old_unprocessed.reload.payload).to be_present
    expect(other_store.reload.payload).to be_present
    expect([ delivery, *recent ].map { |kept| kept.reload.payload }).to all(be_present)
  end

  it "keeps a delivery processed when clearing old payloads fails" do
    delivery = create(:webhook_delivery, event: "product_updated")
    allow(WebhookDelivery).to receive(:forget_old_payloads).and_raise(ActiveRecord::StatementInvalid, "database is locked")
    allow(Rails.logger).to receive(:warn)

    expect { described_class.perform_now(delivery) }.not_to have_enqueued_job(described_class)

    expect(delivery.reload).to have_attributes(status: "processed", error: nil)
    expect(Rails.logger).to have_received(:warn).with(/couldn't clear old payloads/)
  end

  it "records the error and retries after the first delay" do
    delivery = create(:webhook_delivery, event: "product_updated")
    allow_any_instance_of(ProductUpdatedHandler).to receive(:call).and_raise(ArgumentError, "boom")

    freeze_time do
      expect { described_class.perform_now(delivery) }
        .to have_enqueued_job(described_class).with(delivery).at(1.minute.from_now)
    end
    expect(delivery.reload).to have_attributes(status: "retrying", error: "ArgumentError: boom")
  end

  it "waits longer before each retry" do
    delivery = create(:webhook_delivery)
    allow_any_instance_of(ProductUpdatedHandler).to receive(:call).and_raise(ArgumentError, "boom")
    job = described_class.new(delivery)
    job.exception_executions = { "[StandardError]" => 3 }

    freeze_time do
      expect { job.perform_now }.to have_enqueued_job(described_class).at(2.hours.from_now)
    end
  end

  it "marks the delivery failed after the last attempt" do
    delivery = create(:webhook_delivery)
    allow_any_instance_of(ProductUpdatedHandler).to receive(:call).and_raise(ArgumentError, "boom")
    job = described_class.new(delivery)
    job.exception_executions = { "[StandardError]" => described_class::RETRY_DELAYS.size }

    expect { job.perform_now }.not_to have_enqueued_job(described_class)
    expect(delivery.reload).to have_attributes(status: "failed", error: "ArgumentError: boom")
  end

  it "fails at once when Jumpseller refuses a missing scope" do
    delivery = create(:webhook_delivery)
    allow_any_instance_of(ProductUpdatedHandler).to receive(:call).and_raise(Jumpseller::ApiClient::Forbidden.new("forbidden", status: 403))

    expect { described_class.perform_now(delivery) }.not_to have_enqueued_job(described_class)
    expect(delivery.reload).to have_attributes(status: "failed")
  end

  it "clears the error of an earlier attempt once it succeeds" do
    delivery = create(:webhook_delivery, error: "RuntimeError: boom")

    described_class.perform_now(delivery)

    expect(delivery.reload).to have_attributes(status: "processed", error: nil)
  end

  it "does not run a delivery twice" do
    delivery = create(:webhook_delivery, processed_at: 1.minute.ago)
    expect_any_instance_of(ProductUpdatedHandler).not_to receive(:call)

    described_class.perform_now(delivery)
  end

  it "skips deliveries for stores that uninstalled the app" do
    delivery = create(:webhook_delivery, store: create(:store, :uninstalled))
    expect_any_instance_of(ProductUpdatedHandler).not_to receive(:call)

    described_class.perform_now(delivery)

    expect(delivery.reload).to have_attributes(status: "queued")
  end

  it "marks events without a handler as processed" do
    allow(WebhookHandler).to receive(:events).and_return([])
    delivery = create(:webhook_delivery, event: "order_paid")

    described_class.perform_now(delivery)

    expect(delivery.reload).to be_processed
  end

  it "drops the job when the delivery was purged meanwhile" do
    delivery = create(:webhook_delivery)
    job = described_class.new(delivery)
    delivery.delete

    expect { job.perform_now }.not_to raise_error
  end
end
