class StorefrontScriptsController < ApplicationController
  def show
    render_page("StorefrontScript", script_state)
  end

  def create
    storefront_script.install
    render json: script_state
  rescue StorefrontScript::Rejected => error
    render json: { error: error.message }, status: :unprocessable_content
  end

  def destroy
    storefront_script.remove
    render json: script_state
  end

  private

  def storefront_script
    @storefront_script ||= StorefrontScript.new(current_store)
  end

  def script_state
    installed_urls = storefront_script.installed_urls

    {
      scriptUrl: storefront_script.url,
      installed: installed_urls.include?(storefront_script.url),
      outdatedUrls: installed_urls - [ storefront_script.url ]
    }
  end
end
