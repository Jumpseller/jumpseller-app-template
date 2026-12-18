module JumpsellerRequestHelpers
  def sign_in_through_jumpseller(store_id: 1234, store_info: jumpseller_fixture("store_info"), start_path: jumpseller_oauth_start_path)
    stub_jumpseller_token(grant_type: "authorization_code")
    stub_jumpseller_token_info(store_id: store_id)
    stub_jumpseller_api(:get, "store/info", response: store_info)

    get start_path
    state = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("state")
    get jumpseller_oauth_callback_path(code: "authorization-code", state: state)
    Store.find_by(jumpseller_store_id: store_id)
  end

  def expect_login_redirect
    expect(response).to have_http_status(:found)
    expect(URI.parse(response.location).path).to eq(jumpseller_oauth_start_path)
  end
end
