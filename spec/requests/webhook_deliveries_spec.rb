require "rails_helper"

RSpec.describe "Webhook delivery payloads" do
  it "answers 401 to a request without a login" do
    delivery = create(:webhook_delivery)

    get webhook_delivery_path(delivery, store_id: delivery.store.jumpseller_store_id), as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it "shows the payload and error of one of the store's deliveries" do
    store = sign_in_through_jumpseller(store_id: 1234)
    delivery = create(:webhook_delivery, store: store, error: "ArgumentError: boom")

    get webhook_delivery_path(delivery, store_id: 1234), as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq(
      "payload" => { "product" => { "id" => 1001, "name" => "Blue T-Shirt" } }, "error" => "ArgumentError: boom"
    )
  end

  it "doesn't show another store's deliveries" do
    sign_in_through_jumpseller(store_id: 1234)
    delivery = create(:webhook_delivery)

    get webhook_delivery_path(delivery, store_id: 1234), as: :json

    expect(response).to have_http_status(:not_found)
  end
end
