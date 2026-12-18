require "rails_helper"

RSpec.describe StorefrontScript do
  let(:store) { create(:store) }

  it "builds the URL from the app URL and the file's content, so a new version gets a new URL" do
    url = described_class.url(app_url: "https://app.example.com")

    expect(url).to match(%r{\Ahttps://app\.example\.com/storefront\.js\?v=\h{12}\z})
    allow(Digest::SHA256).to receive(:file).and_return(Digest::SHA256.new.update("changed"))
    expect(described_class.url(app_url: "https://app.example.com")).not_to eq(url)
  end

  it "refuses to install a script that storefronts can't load over HTTPS" do
    script = described_class.new(store, url: "http://localhost:3000/storefront.js")

    expect { script.install }.to raise_error(StorefrontScript::Rejected, /HTTPS/)
    expect(a_request(:post, /jsapps/)).not_to have_been_made
  end

  it "lets errors other than validation reach the controller" do
    stub_jumpseller_api(:post, "jsapps", status: 500)

    expect { described_class.new(store).install }.to raise_error(Jumpseller::ApiClient::Error) { |error| expect(error.status).to eq(500) }
  end
end
