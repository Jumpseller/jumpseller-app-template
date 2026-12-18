class UninstallsController < ActionController::API
  wrap_parameters false

  CLOCK_TOLERANCE = 1.minute

  def create
    store_id = request.path_parameters[:store_id]
    store = Store.find_by(jumpseller_store_id: store_id)
    unless signed_by?(store)
      Rails.logger.warn("[uninstall] bad signature for store #{store_id}#{' (no hooks_token saved; older apps sign with it)' if store && store.hooks_token.blank?}")
      return head :unauthorized
    end

    body = JSON.parse(request.raw_post)
    return head :bad_request unless body.is_a?(Hash)
    return head :unprocessable_content unless body["store_id"].to_s == store_id.to_s

    store.mark_uninstalled! if store&.installed? && !stale?(body["uninstalled_at"], store)
    head :ok
  rescue JSON::ParserError
    head :bad_request
  end

  private

  def signed_by?(store)
    Jumpseller::WebhookSignature.valid_body?(
      raw_body: request.raw_post,
      signature: request.headers["Jumpseller-Hmac-Sha256"],
      secrets: [ Rails.configuration.x.jumpseller.app_secret, store&.hooks_token ]
    )
  end

  def stale?(uninstalled_at, store)
    uninstalled_time = Time.zone.parse(uninstalled_at.to_s)
    uninstalled_time.nil? || uninstalled_time < (store.authorized_at || store.installed_at || store.created_at) - CLOCK_TOLERANCE
  rescue ArgumentError
    true
  end
end
