class OAuthController < ApplicationController
  PENDING_LOGIN_LIFETIME = 10.minutes
  PENDING_LOGINS_LIMIT = 5
  PENDING_LOGIN_COOKIE_PREFIX = "jumpseller_login_"
  MAX_RETURN_PATH_LENGTH = 500
  ERROR_MESSAGES = {
    "access_denied" => "Access to your store was not granted, so the app can't open. Open it again from your Jumpseller admin to retry.",
    "invalid_state" => "The login didn't match this browser session. Open the app again from your Jumpseller admin.",
    "other_store" => "Jumpseller logged you in to a different store than the one this admin page belongs to. Reload the admin and open the app again.",
    "invalid_scope" => "Jumpseller doesn't know one of the scopes in JUMPSELLER_SCOPES. Check their spelling against the API reference, and separate them with spaces.",
    "missing_scope" => "Jumpseller refused to share this store's details. Check that JUMPSELLER_SCOPES includes read_store.",
    "failed" => "Jumpseller could not complete the login. Open the app again from your Jumpseller admin."
  }.freeze

  skip_before_action :authenticate_store!, :sync_webhooks_if_out_of_sync
  rescue_from Jumpseller::OAuth::Error, Jumpseller::ApiClient::Error, ActionController::ParameterMissing, with: :login_failed
  rescue_from(Jumpseller::ApiClient::Forbidden) { |error| render_error("missing_scope", error.message) }
  rescue_from Jumpseller::OAuth::Unavailable, with: :jumpseller_unavailable
  rescue_from(Stores::Install::OtherStore) { |error| render_error("other_store", error.message) }

  def start
    state = SecureRandom.urlsafe_base64(32)
    forget_pending_logins if pending_login_cookies.size >= PENDING_LOGINS_LIMIT
    cookies.encrypted[pending_login_cookie(state)] = cookie_options.merge(
      value: { "return_to" => local_path(params[:return_to]), "store_id" => request.query_parameters[:store_id].presence&.to_s },
      expires: PENDING_LOGIN_LIFETIME
    )
    redirect_to Jumpseller::OAuth.new.authorize_url(state: state), allow_other_host: true
  end

  def callback
    pending_login = take_pending_login(params[:state])
    return render_error("invalid_state") unless pending_login
    return render_error(ERROR_MESSAGES.key?(params[:error].to_s) ? params[:error] : "failed", params[:error]) if params[:error].present?

    store = Stores::Install.call(code: params.require(:code), expected_store_id: pending_login["store_id"])
    log_in(store)
    redirect_to with_store_id(pending_login["return_to"] || root_path, store)
  end

  private

  def pending_login_cookie(state)
    "#{PENDING_LOGIN_COOKIE_PREFIX}#{Digest::SHA256.hexdigest(state.to_s).first(32)}"
  end

  def pending_login_cookies
    request.cookies.keys.select { |name| name.start_with?(PENDING_LOGIN_COOKIE_PREFIX) }
  end

  def forget_pending_logins
    pending_login_cookies.each { |name| cookies.delete(name, **cookie_options) }
  end

  def take_pending_login(state)
    return if state.blank?

    name = pending_login_cookie(state)
    pending_login = cookies.encrypted[name]
    cookies.delete(name, **cookie_options)
    pending_login if pending_login.is_a?(Hash)
  end

  def cookie_options
    Rails.application.config.session_options.slice(:same_site, :secure).merge(httponly: true)
  end

  def log_in(store)
    StoreLogins.new(session).add(store)
  end

  def local_path(path)
    path = path.to_s
    return if path.length > MAX_RETURN_PATH_LENGTH || !path.start_with?("/") || path.start_with?("//") || path.include?("\\")

    uri = URI.parse(path)
    path if uri.scheme.nil? && uri.host.nil?
  rescue URI::InvalidURIError
    nil
  end

  def with_store_id(path, store)
    uri = URI.parse(path)
    query = URI.decode_www_form(uri.query.to_s).reject { |name, _value| name == "store_id" }
    uri.query = URI.encode_www_form(query + [ [ "store_id", store.jumpseller_store_id.to_s ] ])
    uri.to_s
  end

  def login_failed(error)
    render_error("failed", "#{error.class}: #{error.message}")
  end

  def render_error(reason, detail = nil)
    Rails.logger.warn("[oauth] #{reason}#{": #{detail.inspect}" if detail}")
    render_error_page("Could not connect to Jumpseller", ERROR_MESSAGES.fetch(reason), status: :unauthorized)
  end
end
