require "rails_helper"

RSpec.describe OrderPaidHandler do
  let(:store) { create(:store, code: "demostore") }

  before { allow(Rails.logger).to receive(:info) }

  it "logs the paid order" do
    described_class.new(store, jumpseller_fixture("order_paid")).call

    expect(Rails.logger).to have_received(:info).with("[webhooks] store demostore order 1042 paid: 25980.0 CLP")
  end

  it "runs when an order_paid delivery is processed" do
    delivery = create(:webhook_delivery, store: store, event: "order_paid", payload: jumpseller_fixture("order_paid"))

    ProcessWebhookJob.perform_now(delivery)

    expect(delivery.reload).to be_processed
    expect(Rails.logger).to have_received(:info).with(/order 1042 paid: 25980.0 CLP/)
  end
end
