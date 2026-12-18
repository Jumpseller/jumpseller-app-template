require "rails_helper"

RSpec.describe PurgeWebhookDeliveriesJob do
  it "deletes deliveries older than the retention period" do
    old = create(:webhook_delivery, created_at: 31.days.ago)
    recent = create(:webhook_delivery, created_at: 1.day.ago)

    described_class.perform_now

    expect(WebhookDelivery.all).to contain_exactly(recent)
    expect { old.reload }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
