require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"

Bundler.require(*Rails.groups)

module JumpsellerApp
  class Application < Rails::Application
    config.load_defaults 8.1
    config.autoload_lib(ignore: %w[assets tasks])
    config.generators.system_tests = nil
    config.generators.test_framework :rspec

    config.session_store :cookie_store,
      key: "_jumpseller_app_session",
      same_site: Rails.env.test? ? :lax : :none,
      secure: !Rails.env.test?,
      expire_after: 12.hours

    config.action_dispatch.default_headers.delete("X-Frame-Options")

    config.active_record.encryption.primary_key = ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
    config.active_record.encryption.deterministic_key = ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"]
    config.active_record.encryption.key_derivation_salt = ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"]

    app_url = ENV.fetch("APP_URL", "").chomp("/")

    config.x.jumpseller.app_id = ENV["JUMPSELLER_APP_ID"]
    config.x.jumpseller.app_secret = ENV["JUMPSELLER_APP_SECRET"]
    config.x.jumpseller.scopes = ENV.fetch("JUMPSELLER_SCOPES", "read_store read_hooks write_hooks read_products write_products read_orders read_customers read_jsapps write_jsapps")
    config.x.jumpseller.app_url = app_url
    config.x.jumpseller.redirect_uri = "#{app_url}/auth/jumpseller/callback"
    config.x.jumpseller.webhooks_url = "#{app_url}/webhooks/jumpseller"
    config.x.jumpseller.accounts_url = ENV.fetch("JUMPSELLER_ACCOUNTS_URL", "https://accounts.jumpseller.com").chomp("/")
    config.x.jumpseller.api_url = ENV.fetch("JUMPSELLER_API_URL", "https://api.jumpseller.com/v1").chomp("/")
    config.x.jumpseller.admin_domain = ENV["JUMPSELLER_ADMIN_DOMAIN"].presence || "jumpseller.com"
    config.x.jumpseller.frame_ancestors = ENV.fetch("JUMPSELLER_FRAME_ANCESTORS", "https://*.jumpseller.com").split
  end
end
