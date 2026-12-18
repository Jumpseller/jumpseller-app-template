require "rails_helper"

RSpec.describe ApplicationController, type: :controller do
  controller do
    skip_before_action :authenticate_store!, :sync_webhooks_if_out_of_sync

    def create
      head :ok
    end
  end

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  it "answers 401 to a JSON request with a stale CSRF token, so apiFetch reloads the page" do
    post :create, format: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it "asks to reload an HTML form with a stale CSRF token" do
    post :create

    expect(response).to have_http_status(:unprocessable_content)
  end
end
