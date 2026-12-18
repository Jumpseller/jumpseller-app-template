class ApplicationController < ActionController::Base
  LAST_PAGE = 10_000
  MAX_QUERY_LENGTH = 100
  ADMIN_LOCALES = %w[ar bg cs en fr de is it lv nl pt br es cl co mx es-PE es-AR es-EC es-UY sv tr ru].freeze

  rescue_from Jumpseller::ApiClient::Error, with: :jumpseller_unavailable
  include JumpsellerAuthentication
  rescue_from Jumpseller::ApiClient::Forbidden, with: :missing_permission
  rescue_from Jumpseller::ApiClient::NotFound, with: :not_found_in_jumpseller
  rescue_from Jumpseller::OAuth::Unavailable, with: :jumpseller_unavailable
  rescue_from ActionController::InvalidAuthenticityToken, with: :page_expired
  before_action :remember_admin_locale

  private

  def current_page
    params[:page].to_s.to_i.clamp(1, LAST_PAGE)
  end

  def remember_admin_locale
    session[:admin_locale] = params[:locale] if ADMIN_LOCALES.include?(params[:locale])
  end

  def admin_url
    current_store.admin_url(locale: session[:admin_locale])
  end

  def search_query
    params[:query].to_s.squish.first(MAX_QUERY_LENGTH).presence
  end

  def render_page(component, props = {}, status: :ok)
    render "shared/page", locals: { component: component, props: props }, status: status
  end

  def render_error_page(title, message, status:)
    return render(json: { error: message }, status: status) if json_request?

    render_page("ErrorPage", { title: title, message: message }, status: status)
  end

  def page_expired
    return head(:unauthorized) if json_request?

    render_error_page("Page expired", "This page was open for too long. Reload it and try again.", status: :unprocessable_content)
  end

  def missing_permission(error)
    Rails.logger.warn("[api] #{error.message}")
    render_error_page("Missing permission", "Jumpseller refused this request. Check that JUMPSELLER_SCOPES includes the scope it needs.", status: :forbidden)
  end

  def not_found_in_jumpseller(error)
    Rails.logger.info("[api] #{error.message}")
    render_error_page("Not found", "Jumpseller couldn't find what this page asked for. It may have been deleted.", status: :not_found)
  end

  def jumpseller_unavailable(error)
    Rails.logger.warn("[api] #{error.message}")
    render_error_page("Jumpseller didn't answer", "The request to Jumpseller failed. Try again in a moment.", status: :bad_gateway)
  end
end
