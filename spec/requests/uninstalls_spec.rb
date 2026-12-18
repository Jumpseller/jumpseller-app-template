require "rails_helper"

RSpec.describe "App uninstall callback" do
  let(:store) { create(:store, jumpseller_store_id: 1234) }
  let(:body) { { app_code: "my-app", app_name: "My App", store_id: 1234, uninstalled_at: "2026-12-11T12:00:00Z" }.to_json }

  before { travel_to Time.zone.parse("2026-12-11T12:00:10Z") }

  def uninstall(store_id: 1234, secret: "test-app-secret")
    post app_uninstalled_path(store_id: store_id), params: body, headers: {
      "Content-Type" => "application/json",
      "Jumpseller-Event" => "app_uninstalled",
      "Jumpseller-Hmac-Sha256" => sign_jumpseller(body, secret)
    }
  end

  it "marks the store as uninstalled when signed with the app secret" do
    create(:webhook, store: store)

    uninstall

    expect(response).to have_http_status(:ok)
    expect(store.reload).not_to be_installed
    expect(store.access_token).to be_nil
    expect(store.webhooks).to be_empty
  end

  it "rejects a signed body that isn't a JSON object" do
    post app_uninstalled_path(store_id: 1234), params: "[1]", headers: {
      "Content-Type" => "application/json",
      "Jumpseller-Hmac-Sha256" => sign_jumpseller("[1]", "test-app-secret")
    }

    expect(response).to have_http_status(:bad_request)
  end

  it "rejects a bad signature" do
    store

    uninstall(secret: "wrong")

    expect(response).to have_http_status(:unauthorized)
    expect(store.reload).to be_installed
  end

  it "rejects a body for a different store" do
    create(:store, jumpseller_store_id: 999)

    uninstall(store_id: 999)

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "accepts a signed callback for a store it doesn't know" do
    post app_uninstalled_path(store_id: 555), params: body.sub("1234", "555"), headers: {
      "Content-Type" => "application/json",
      "Jumpseller-Hmac-Sha256" => sign_jumpseller(body.sub("1234", "555"), "test-app-secret")
    }

    expect(response).to have_http_status(:ok)
  end

  it "ignores a late callback when the store authorized the app again since" do
    store.update!(installed_at: 1.month.ago, authorized_at: Time.zone.parse("2026-12-11T14:00:00Z"))

    uninstall

    expect(store.reload).to be_installed
  end

  it "accepts an uninstall that happened within a minute of the last login" do
    store.update!(authorized_at: Time.zone.parse("2026-12-11T12:00:30Z"))

    uninstall

    expect(store.reload).not_to be_installed
  end

  it "ignores a replayed callback from before the store reinstalled" do
    store.update!(installed_at: Time.zone.parse("2026-12-11T14:00:00Z"), authorized_at: nil)

    uninstall

    expect(response).to have_http_status(:ok)
    expect(store.reload).to be_installed
  end
end
