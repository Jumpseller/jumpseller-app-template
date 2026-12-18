require "rails_helper"

RSpec.describe Store do
  describe "#fresh_access_token" do
    it "returns the stored token while it is valid" do
      store = create(:store)

      expect(store.fresh_access_token).to eq("valid-access-token")
    end

    it "refreshes the token when it is about to expire" do
      store = create(:store, :expired_token)
      refresh = stub_jumpseller_token(grant_type: "refresh_token")

      expect(store.fresh_access_token).to eq("access-token-from-jumpseller")
      expect(refresh).to have_been_requested.once
      expect(store.reload.refresh_token).to eq("refresh-token-from-jumpseller")
      expect(store.token_expires_at).to be_within(5.seconds).of(1.hour.from_now)
    end

    it "uses the token another process refreshed before it took the refresh lock" do
      store = create(:store, :expired_token)
      refresh = stub_jumpseller_token(status: 400, response: { error: "invalid_grant" })
      Store.find(store.id).update!(access_token: "refreshed-elsewhere", token_expires_at: 1.hour.from_now)

      expect(store.fresh_access_token).to eq("refreshed-elsewhere")
      expect(refresh).not_to have_been_requested
    end

    it "uses a token saved by a login while its own refresh failed" do
      store = create(:store, :expired_token)
      stub_request(:post, "#{JumpsellerHelpers::ACCOUNTS_URL}/oauth/token").to_return do
        Store.find(store.id).update!(access_token: "saved-by-a-login", token_expires_at: 1.hour.from_now)
        { status: 400, body: { error: "invalid_grant" }.to_json, headers: { "Content-Type" => "application/json" } }
      end

      expect(store.fresh_access_token).to eq("saved-by-a-login")
    end

    it "waits for a refresh another process is running and uses its token" do
      store = create(:store, :expired_token)
      Store.where(id: store.id).update_all(token_refresh_started_at: Time.current)
      refresh = stub_jumpseller_token(grant_type: "refresh_token")
      allow(store).to receive(:sleep) do
        Store.find(store.id).update!(access_token: "refreshed-elsewhere", token_expires_at: 1.hour.from_now, token_refresh_started_at: nil)
      end

      expect(store.fresh_access_token).to eq("refreshed-elsewhere")
      expect(refresh).not_to have_been_requested
    end

    it "refreshes the token itself when the other refresh ends without a new token" do
      store = create(:store, :expired_token)
      Store.where(id: store.id).update_all(token_refresh_started_at: Time.current)
      refresh = stub_jumpseller_token(grant_type: "refresh_token")
      allow(store).to receive(:sleep) { Store.where(id: store.id).update_all(token_refresh_started_at: nil) }

      expect(store.fresh_access_token).to eq("access-token-from-jumpseller")
      expect(refresh).to have_been_requested.once
    end

    it "takes over a refresh left behind by a crashed process" do
      store = create(:store, :expired_token)
      Store.where(id: store.id).update_all(token_refresh_started_at: 2.minutes.ago)
      stub_jumpseller_token(grant_type: "refresh_token")

      expect(store.fresh_access_token).to eq("access-token-from-jumpseller")
      expect(store.reload.token_refresh_started_at).to be_nil
    end

    it "gives up when another refresh takes too long" do
      store = create(:store, :expired_token)
      Store.where(id: store.id).update_all(token_refresh_started_at: Time.current)
      refresh = stub_jumpseller_token(grant_type: "refresh_token")
      allow(store).to receive(:sleep) { travel(5.seconds) }

      expect { store.fresh_access_token }.to raise_error(Jumpseller::OAuth::Unavailable, /still running/)
      expect(refresh).not_to have_been_requested
    end

    it "lets the next caller refresh after a failed refresh" do
      store = create(:store, :expired_token)
      stub_jumpseller_token(status: 400, response: { error: "invalid_grant" })

      expect { store.fresh_access_token }.to raise_error(Jumpseller::OAuth::Error)
      expect(store.reload.token_refresh_started_at).to be_nil
    end

    it "keeps using a still valid token when an early refresh fails" do
      store = create(:store, token_expires_at: 20.seconds.from_now)
      stub_request(:post, "#{JumpsellerHelpers::ACCOUNTS_URL}/oauth/token").to_timeout

      expect(store.fresh_access_token).to eq("valid-access-token")
    end

    it "raises when Jumpseller rejects the refresh token" do
      store = create(:store, :expired_token)
      stub_jumpseller_token(status: 400, response: { error: "invalid_grant" })

      expect { store.fresh_access_token }.to raise_error(Jumpseller::OAuth::Error, /invalid_grant/)
    end
  end

  describe "#mark_uninstalled!" do
    it "forgets the tokens, webhooks and received payloads" do
      store = create(:store, hooks_token: "legacy-token")
      create(:webhook, store: store)
      create(:webhook_delivery, store: store)

      store.mark_uninstalled!

      expect(store.reload).to have_attributes(installed?: false, installation_id: nil, access_token: nil, refresh_token: nil, hooks_token: nil)
      expect(store.webhooks).to be_empty
      expect(store.webhook_deliveries).to be_empty
    end
  end

  it "encrypts tokens at rest" do
    store = create(:store)
    raw = Store.connection.select_value("SELECT access_token FROM stores WHERE id = #{store.id}")

    expect(raw).not_to include("valid-access-token")
  end

  describe "#admin_url" do
    it "points at the store's admin" do
      expect(build(:store, code: "demostore").admin_url).to eq("https://demostore.jumpseller.com/admin")
    end

    it "adds the admin's locale when it is known" do
      expect(build(:store, code: "demostore").admin_url(locale: "es-PE")).to eq("https://demostore.jumpseller.com/admin/es-PE")
    end

    it "is nil without an admin domain, instead of a broken URL" do
      allow(Rails.configuration.x.jumpseller).to receive(:admin_domain).and_return("")

      expect(build(:store, code: "demostore").admin_url).to be_nil
    end

    it "is nil until the store's code is known" do
      expect(build(:store, code: nil).admin_url).to be_nil
    end
  end
end
