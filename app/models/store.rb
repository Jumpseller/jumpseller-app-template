class Store < ApplicationRecord
  TOKEN_EXPIRY_SKEW = 30.seconds
  TOKEN_REFRESH_LOCK_TTL = 1.minute
  TOKEN_REFRESH_WAIT = 20.seconds
  TOKEN_REFRESH_POLL_INTERVAL = 0.2
  WEBHOOK_SYNC_COOLDOWN = 10.minutes

  encrypts :access_token, :refresh_token, :hooks_token

  has_many :webhooks, dependent: :destroy
  has_many :webhook_deliveries, dependent: :destroy

  scope :installed, -> { where(uninstalled_at: nil) }

  validates :jumpseller_store_id, presence: true

  def api
    Jumpseller::ApiClient.new(self)
  end

  def installed?
    uninstalled_at.nil?
  end

  def webhooks_out_of_sync?
    registered = webhooks.pluck(:event, :jumpseller_hook_id)
    registered.map(&:first).sort != WebhookHandler.events || registered.any? { |_event, hook_id| hook_id.nil? }
  end

  def sync_webhooks_later(force: false)
    return false unless force || webhooks_sync_requested_at.nil? || webhooks_sync_requested_at < WEBHOOK_SYNC_COOLDOWN.ago

    job = SyncWebhooksJob.perform_later(self)
    update_column(:webhooks_sync_requested_at, Time.current) if job
    job
  end

  def save_tokens!(tokens)
    update!(
      access_token: tokens.fetch("access_token"),
      refresh_token: tokens["refresh_token"].presence || refresh_token,
      token_expires_at: Time.zone.at(tokens.fetch("created_at", Time.now.to_i) + tokens.fetch("expires_in")),
      scopes: tokens["scope"].presence || scopes
    )
  end

  def fresh_access_token(force: false)
    return access_token unless force || token_expiring?

    stale_token = access_token
    refresh_tokens_once(stale_token)
    access_token
  rescue Jumpseller::OAuth::Error
    reload
    return access_token if refreshed_since?(stale_token)
    return access_token if !force && token_expires_at&.future?

    raise
  end

  def sync_store_info!
    info = api.get("store/info").fetch("store")
    update!(code: info["code"], name: info["name"], hooks_token: info["hooks_token"])
    info
  end

  def mark_uninstalled!
    transaction do
      webhooks.destroy_all
      webhook_deliveries.delete_all
      update!(uninstalled_at: Time.current, installation_id: nil, access_token: nil, refresh_token: nil, token_expires_at: nil, hooks_token: nil)
    end
  end

  def admin_url(locale: nil)
    domain = Rails.configuration.x.jumpseller.admin_domain
    return if code.blank? || domain.blank?

    [ "https://#{code}.#{domain}/admin", locale ].compact.join("/")
  end

  private

  def token_expiring?
    token_expires_at.nil? || token_expires_at <= TOKEN_EXPIRY_SKEW.from_now
  end

  def refreshed_since?(stale_token)
    access_token != stale_token && !token_expiring?
  end

  def refresh_tokens_once(stale_token)
    lock = acquire_token_refresh_lock(stale_token)
    return unless lock

    reload
    save_tokens!(Jumpseller::OAuth.new.refresh(refresh_token)) unless refreshed_since?(stale_token)
  ensure
    Store.where(id: id, token_refresh_started_at: lock).update_all(token_refresh_started_at: nil) if lock
  end

  def acquire_token_refresh_lock(stale_token)
    give_up_at = TOKEN_REFRESH_WAIT.from_now
    loop do
      lock = Time.current.floor(6)
      claimed = Store.where(id: id).where("token_refresh_started_at IS NULL OR token_refresh_started_at < ?", TOKEN_REFRESH_LOCK_TTL.ago)
        .update_all(token_refresh_started_at: lock)
      return lock if claimed == 1

      reload
      return if refreshed_since?(stale_token)
      raise Jumpseller::OAuth::Unavailable, "another token refresh for store #{jumpseller_store_id} is still running" if Time.current >= give_up_at

      sleep(TOKEN_REFRESH_POLL_INTERVAL)
    end
  end
end
