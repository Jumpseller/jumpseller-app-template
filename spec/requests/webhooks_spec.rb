require "rails_helper"

RSpec.describe "Jumpseller webhooks" do
  let(:store) { create(:store, code: "demostore") }
  let!(:webhook) { create(:webhook, store: store, event: "product_updated") }
  let(:body) { jumpseller_fixture("product_updated").to_json }

  def deliver(body:, secret: webhook.token, event: "product_updated", timestamp: Time.current.to_i.to_s, delivery_id: SecureRandom.uuid, store_code: store.code)
    post jumpseller_webhooks_path, params: body, headers: {
      "Content-Type" => "application/json",
      "Jumpseller-Store-Code" => store_code,
      "Jumpseller-Event" => event,
      "Jumpseller-Timestamp" => timestamp,
      "Jumpseller-Delivery-Id" => delivery_id,
      "Jumpseller-Signature" => sign_jumpseller("#{timestamp}.#{delivery_id}.#{body}", secret)
    }
  end

  it "answers Jumpseller's reachability check" do
    get "/webhooks/jumpseller"

    expect(response).to have_http_status(:ok)
  end

  it "stores a signed delivery and processes it in the background" do
    expect { deliver(body: body) }.to have_enqueued_job(ProcessWebhookJob)

    expect(response).to have_http_status(:ok)
    expect(store.webhook_deliveries.last).to have_attributes(event: "product_updated", payload: JSON.parse(body))
  end

  it "accepts the store's hooks_token for apps created before per-hook tokens" do
    store.update!(hooks_token: "legacy-store-hooks-token")

    deliver(body: body, secret: "legacy-store-hooks-token")

    expect(response).to have_http_status(:ok)
  end

  it "drops the delivery when it can't be queued, so Jumpseller retries" do
    allow(ProcessWebhookJob).to receive(:perform_later).and_raise(ActiveRecord::StatementInvalid, "database is locked")

    expect { deliver(body: body) }.to raise_error(ActiveRecord::StatementInvalid)
    expect(WebhookDelivery.count).to eq(0)
  end

  it "rejects a bad signature" do
    deliver(body: body, secret: "f" * 32)

    expect(response).to have_http_status(:unauthorized)
    expect(WebhookDelivery.count).to eq(0)
  end

  it "rejects a replayed old delivery" do
    deliver(body: body, timestamp: 1.hour.ago.to_i.to_s)

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects a signed body that isn't a JSON object" do
    deliver(body: "[1]")

    expect(response).to have_http_status(:bad_request)
    expect(WebhookDelivery.count).to eq(0)
  end

  it "rejects deliveries without a store code" do
    deliver(body: body, store_code: "")

    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects unknown stores" do
    deliver(body: body, store_code: "unknown")

    expect(response).to have_http_status(:unauthorized)
  end

  it "does not queue a duplicate of a delivery that already has a job" do
    deliver(body: body, delivery_id: "same-id")

    expect { deliver(body: body, delivery_id: "same-id") }.not_to have_enqueued_job(ProcessWebhookJob)
    expect(response).to have_http_status(:ok)
  end

  it "answers 503 and forgets the delivery when it can't be queued, so Jumpseller sends it again" do
    allow(ProcessWebhookJob).to receive(:perform_later).and_return(false)

    deliver(body: body)

    expect(response).to have_http_status(:service_unavailable)
    expect(WebhookDelivery.count).to eq(0)
  end

  it "ignores a delivery it has already received" do
    deliver(body: body, delivery_id: "same-id")
    WebhookDelivery.last.update!(processed_at: Time.current)

    expect { deliver(body: body, delivery_id: "same-id") }.not_to have_enqueued_job(ProcessWebhookJob)
    expect(response).to have_http_status(:ok)
    expect(WebhookDelivery.count).to eq(1)
  end
end
