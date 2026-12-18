module JumpsellerHelpers
  ACCOUNTS_URL = "https://accounts.jumpseller.com".freeze
  API_URL = "https://api.jumpseller.com/v1".freeze

  def jumpseller_fixture(name)
    JSON.parse(Rails.root.join("spec/fixtures/jumpseller/#{name}.json").read)
  end

  def stub_jumpseller_api(method, path, response: {}, status: 200, query: nil)
    stub = stub_request(method, "#{API_URL}/#{path}.json")
    stub = stub.with(query: hash_including(query)) if query
    stub.to_return(status: status, body: response.to_json, headers: { "Content-Type" => "application/json" })
  end

  def stub_jumpseller_token(response: jumpseller_fixture("token").merge("created_at" => Time.current.to_i), status: 200, grant_type: nil)
    stub = stub_request(:post, "#{ACCOUNTS_URL}/oauth/token")
    stub = stub.with(body: hash_including("grant_type" => grant_type)) if grant_type
    stub.to_return(status: status, body: response.to_json, headers: { "Content-Type" => "application/json" })
  end

  def stub_jumpseller_token_info(store_id:)
    stub_request(:get, "#{ACCOUNTS_URL}/oauth/token/info")
      .to_return(status: 200, body: jumpseller_fixture("token_info").merge("store_id" => store_id).to_json, headers: { "Content-Type" => "application/json" })
  end

  def sign_jumpseller(payload, secret)
    Jumpseller::WebhookSignature.sign(payload, secret)
  end
end
