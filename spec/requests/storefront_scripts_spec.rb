require "rails_helper"

RSpec.describe "Storefront script" do
  let(:not_found) { { status: 404, body: { message: "This app doesn't have any JsApps" }.to_json, headers: { "Content-Type" => "application/json" } } }

  def jsapps_with_current_script
    jumpseller_fixture("jsapps").tap { |jsapps| jsapps.first["js_app"]["url"] = StorefrontScript.url }
  end

  def page_props
    JSON.parse(Nokogiri::HTML(response.body).at_css("#app")["data-props"])
  end

  it "sends visitors without a session through OAuth" do
    get storefront_script_path(store_id: 1234)

    expect_login_redirect
  end

  it "answers 401 to JSON requests without a session" do
    post storefront_script_path(store_id: 1234), headers: { "Accept" => "application/json" }

    expect(response).to have_http_status(:unauthorized)
  end

  it "shows the script as not installed when Jumpseller has no JsApps for the app" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "jsapps", status: 404, response: { message: "This app doesn't have any JsApps" })

    get storefront_script_path(store_id: 1234)

    expect(response).to have_http_status(:ok)
    expect(page_props).to include("installed" => false, "outdatedUrls" => [])
    expect(page_props["scriptUrl"]).to start_with("https://skeleton.example.com/storefront.js?v=")
  end

  it "shows the script as installed" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "jsapps", response: jsapps_with_current_script)

    get storefront_script_path(store_id: 1234)

    expect(page_props).to include("installed" => true, "outdatedUrls" => [], "scriptUrl" => StorefrontScript.url)
  end

  it "lists a copy installed from an old APP_URL, and ignores the app's other scripts" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "jsapps", response: jumpseller_fixture("jsapps"))

    get storefront_script_path(store_id: 1234)

    expect(page_props).to include("installed" => false, "outdatedUrls" => [ "https://old-tunnel.ngrok-free.app/storefront.js?v=0123456789ab" ])
  end

  it "explains a missing scope" do
    sign_in_through_jumpseller(store_id: 1234)
    stub_jumpseller_api(:get, "jsapps", status: 403)

    get storefront_script_path(store_id: 1234)

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("JUMPSELLER_SCOPES")
  end

  describe "installing" do
    it "adds the script to every page and answers the new state" do
      sign_in_through_jumpseller(store_id: 1234)
      create_jsapp = stub_request(:post, "#{JumpsellerHelpers::API_URL}/jsapps.json")
        .with(body: { app: { url: StorefrontScript.url, template: "layout", element: "body" } })
        .to_return(status: 200, body: jumpseller_fixture("jsapp").to_json, headers: { "Content-Type" => "application/json" })
      stub_jumpseller_api(:get, "jsapps", response: jsapps_with_current_script)

      post storefront_script_path(store_id: 1234), headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("installed" => true, "outdatedUrls" => [])
      expect(create_jsapp).to have_been_requested
    end

    it "answers Jumpseller's validation errors as readable JSON" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:post, "jsapps", status: 400, response: { errors: [ "Url is invalid", "Element is not included in the list" ] })

      post storefront_script_path(store_id: 1234), headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq("Url is invalid and Element is not included in the list")
    end
  end

  describe "removing" do
    it "deletes the app's copies of the script and keeps its other scripts" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "jsapps", response: jumpseller_fixture("jsapps")).then.to_return(not_found)
      delete_jsapp = stub_jumpseller_api(:delete, "jsapps/7", response: { message: "JsApp deleted" })

      delete storefront_script_path(store_id: 1234), headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("installed" => false, "outdatedUrls" => [])
      expect(delete_jsapp).to have_been_requested
      expect(a_request(:delete, "#{JumpsellerHelpers::API_URL}/jsapps/8.json")).not_to have_been_made
    end

    it "succeeds when nothing is installed" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "jsapps", status: 404, response: { message: "This app doesn't have any JsApps" })

      delete storefront_script_path(store_id: 1234), headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("installed" => false)
      expect(a_request(:delete, /jsapps/)).not_to have_been_made
    end

    it "succeeds when the script was already deleted in Jumpseller" do
      sign_in_through_jumpseller(store_id: 1234)
      stub_jumpseller_api(:get, "jsapps", response: jsapps_with_current_script).then.to_return(not_found)
      stub_jumpseller_api(:delete, "jsapps/7", status: 404, response: { message: "JsApp not found" })

      delete storefront_script_path(store_id: 1234), headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("installed" => false)
    end
  end
end
