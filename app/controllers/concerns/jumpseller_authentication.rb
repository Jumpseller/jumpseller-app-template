module JumpsellerAuthentication
  extend ActiveSupport::Concern

  REAUTHENTICATION_COOLDOWN = 30.seconds
  LOGIN_REJECTED_MESSAGE = "Jumpseller rejected the app's access right after logging in. Open the app again from your Jumpseller admin.".freeze

  included do
    before_action :authenticate_store!
    before_action :sync_webhooks_if_out_of_sync
    helper_method :current_store
    rescue_from Jumpseller::ApiClient::Unauthorized, Jumpseller::OAuth::Error, with: :reauthenticate
  end

  private

  def current_store
    return @current_store if defined?(@current_store)

    installation_id = requested_store_id && store_logins.installation_id(requested_store_id)
    @current_store = installation_id && Store.installed.find_by(jumpseller_store_id: requested_store_id, installation_id: installation_id)
  end

  def requested_store_id
    request.query_parameters[:store_id].presence&.to_s
  end

  def store_logins
    @store_logins ||= StoreLogins.new(session)
  end

  def logged_in_at
    requested_store_id && store_logins.logged_in_at(requested_store_id)
  end

  def default_url_options
    current_store ? super.merge(store_id: current_store.jumpseller_store_id) : super
  end

  def authenticate_store!
    return reauthenticate unless current_store

    reauthenticate if missing_scopes? && !just_logged_in?
  end

  def missing_scopes?
    current_store.scopes.present? && (Rails.configuration.x.jumpseller.scopes.split - current_store.scopes.split).any?
  end

  def just_logged_in?
    current_store.present? && logged_in_at > REAUTHENTICATION_COOLDOWN.ago
  end

  def sync_webhooks_if_out_of_sync
    current_store.sync_webhooks_later if current_store&.webhooks_out_of_sync?
  rescue StandardError => e
    Rails.logger.warn("[webhooks] could not queue a webhook sync for store #{current_store.code}: #{e.class}: #{e.message}")
  end

  def reauthenticate(error = nil)
    rejected_right_after_login = just_logged_in?
    store_logins.remove(requested_store_id) if requested_store_id
    return login_rejected(error) if rejected_right_after_login
    return head(:unauthorized) if json_request?

    return_to = request.fullpath if request.get? || request.head?
    redirect_to jumpseller_oauth_start_path(return_to: return_to, store_id: requested_store_id)
  end

  def login_rejected(error)
    Rails.logger.warn("[auth] not logging in again right after a login: #{error&.class}: #{error&.message}")
    return render(json: { error: LOGIN_REJECTED_MESSAGE }, status: :forbidden) if json_request?

    render_error_page("Could not connect to Jumpseller", LOGIN_REJECTED_MESSAGE, status: :unauthorized)
  end

  def json_request?
    request.xhr? || request.format.json?
  end
end
