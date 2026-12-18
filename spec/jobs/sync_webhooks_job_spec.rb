require "rails_helper"

RSpec.describe SyncWebhooksJob do
  let(:store) { create(:store) }
  let(:url) { "https://skeleton.example.com/webhooks/jumpseller" }

  before { allow(WebhookHandler).to receive(:events).and_return(%w[order_paid product_updated]) }

  def remote_hook(id, event, hook_url = url)
    { "hook" => { "id" => id, "event" => event, "url" => hook_url, "application_id" => 42 } }
  end

  it "creates missing hooks, takes over existing ones and deletes the rest" do
    stub_jumpseller_api(:get, "hooks", response: jumpseller_fixture("hooks"))
    create_hook = stub_jumpseller_api(:post, "hooks", response: { hook: { id: 777, event: "order_paid" } })
    update_hook = stub_jumpseller_api(:put, "hooks/501", response: { hook: { id: 501 } })
    delete_hook = stub_jumpseller_api(:delete, "hooks/502", response: { message: "OK" })

    described_class.perform_now(store)

    expect(store.webhooks.pluck(:event, :jumpseller_hook_id)).to contain_exactly([ "order_paid", 777 ], [ "product_updated", 501 ])
    tokens = store.webhooks.to_h { |webhook| [ webhook.event, webhook.token ] }
    expect(create_hook.with(body: { hook: { event: "order_paid", url: url, token: tokens["order_paid"] } }.to_json)).to have_been_requested
    expect(update_hook.with(body: { hook: { event: "product_updated", url: url, token: tokens["product_updated"] } }.to_json)).to have_been_requested
    expect(delete_hook).to have_been_requested
  end

  it "does nothing when every hook is already registered" do
    create(:webhook, store: store, event: "product_updated", jumpseller_hook_id: 501)
    create(:webhook, store: store, event: "order_paid", jumpseller_hook_id: 601)
    stub_jumpseller_api(:get, "hooks", response: [ remote_hook(501, "product_updated"), remote_hook(601, "order_paid") ])

    described_class.perform_now(store)

    expect(a_request(:any, %r{/hooks(/\d+)?\.json}).with { |request| request.method != :get }).not_to have_been_made
  end

  it "moves hooks to a new app URL, even after the local database was reset" do
    create(:webhook, store: store, event: "product_updated", jumpseller_hook_id: 501)
    old_url = "https://old-tunnel.example.com/webhooks/jumpseller"
    stub_jumpseller_api(:get, "hooks", response: [ remote_hook(501, "product_updated", old_url), remote_hook(601, "order_paid", old_url) ])
    update_501 = stub_jumpseller_api(:put, "hooks/501", response: { hook: { id: 501 } })
    update_601 = stub_jumpseller_api(:put, "hooks/601", response: { hook: { id: 601 } })

    described_class.perform_now(store)

    expect(update_501.with(body: hash_including("hook" => hash_including("url" => url)))).to have_been_requested
    expect(update_601.with(body: hash_including("hook" => hash_including("url" => url)))).to have_been_requested
    expect(store.webhooks.find_by(event: "order_paid").jumpseller_hook_id).to eq(601)
    expect(a_request(:post, /hooks/)).not_to have_been_made
    expect(a_request(:delete, /hooks/)).not_to have_been_made
  end

  it "sends the token that is saved locally, so concurrent runs agree" do
    existing = create(:webhook, store: store, event: "order_paid", jumpseller_hook_id: nil)
    stub_jumpseller_api(:get, "hooks", response: [ remote_hook(501, "product_updated"), remote_hook(601, "order_paid") ])
    stub_jumpseller_api(:put, "hooks/501", response: { hook: { id: 501 } })
    update_601 = stub_jumpseller_api(:put, "hooks/601", response: { hook: { id: 601 } })

    described_class.perform_now(store)

    expect(update_601.with(body: hash_including("hook" => hash_including("token" => existing.token)))).to have_been_requested
    expect(existing.reload.token).to eq(existing.token)
  end

  it "registers the other events when one fails, keeps that event's hooks, then retries" do
    stub_jumpseller_api(:get, "hooks", response: [ remote_hook(601, "order_paid") ])
    stub_jumpseller_api(:put, "hooks/601", status: 500)
    stub_jumpseller_api(:post, "hooks", response: { hook: { id: 900 } })

    expect { described_class.perform_now(store) }.to have_enqueued_job(described_class)
    expect(store.webhooks.find_by(event: "product_updated").jumpseller_hook_id).to eq(900)
    expect(a_request(:delete, /hooks/)).not_to have_been_made
  end

  it "removes everything when the app handles no events" do
    allow(WebhookHandler).to receive(:events).and_return([])
    create(:webhook, store: store, event: "product_updated", jumpseller_hook_id: 501)
    stub_jumpseller_api(:get, "hooks", response: jumpseller_fixture("hooks"))
    deletes = [ 501, 502 ].map { |id| stub_jumpseller_api(:delete, "hooks/#{id}", response: { message: "OK" }) }

    described_class.perform_now(store)

    deletes.each { |stub| expect(stub).to have_been_requested }
    expect(store.webhooks).to be_empty
  end

  it "carries on when a hook it wants to delete is already gone" do
    stub_jumpseller_api(:get, "hooks", response: [ remote_hook(601, "order_paid"), remote_hook(602, "product_updated"), remote_hook(603, "customer_created") ])
    stub_jumpseller_api(:put, "hooks/601", response: { hook: { id: 601 } })
    stub_jumpseller_api(:put, "hooks/602", response: { hook: { id: 602 } })
    stub_jumpseller_api(:delete, "hooks/603", status: 404)

    expect { described_class.perform_now(store) }.not_to raise_error
    expect(store.webhooks.pluck(:jumpseller_hook_id)).to contain_exactly(601, 602)
  end

  it "skips uninstalled stores" do
    store = create(:store, :uninstalled)

    described_class.perform_now(store)

    expect(a_request(:any, /api.jumpseller.com/)).not_to have_been_made
  end
end
