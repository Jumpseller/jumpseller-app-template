require "rails_helper"

RSpec.describe Jumpseller::WebhookSignature do
  let(:body) { '{"product":{"id":1}}' }
  let(:timestamp) { Time.current.to_i.to_s }
  let(:delivery_id) { "8f0c9a1e-delivery" }
  let(:secret) { "a" * 32 }

  def valid?(signature: sign_jumpseller("#{timestamp}.#{delivery_id}.#{body}", secret), at: timestamp, secrets: [ secret ])
    described_class.valid_delivery?(raw_body: body, timestamp: at, delivery_id: delivery_id, signature: signature, secrets: secrets)
  end

  it "accepts a delivery signed with any of the secrets" do
    expect(valid?(secrets: [ nil, "other", secret ])).to be(true)
  end

  it "rejects a wrong signature" do
    expect(valid?(signature: sign_jumpseller(body, secret))).to be(false)
  end

  it "rejects stale or future timestamps" do
    stale = 10.minutes.ago.to_i.to_s
    signature = sign_jumpseller("#{stale}.#{delivery_id}.#{body}", secret)

    expect(valid?(signature: signature, at: stale)).to be(false)
  end

  it "rejects missing headers" do
    expect(valid?(signature: nil)).to be(false)
    expect(valid?(at: nil)).to be(false)
  end

  it "verifies body-only signatures" do
    expect(described_class.valid_body?(raw_body: body, signature: sign_jumpseller(body, secret), secrets: [ secret ])).to be(true)
    expect(described_class.valid_body?(raw_body: body, signature: sign_jumpseller(body, "x"), secrets: [ secret ])).to be(false)
  end
end
