module Stores
  class Install
    class OtherStore < StandardError; end

    def self.call(code:, expected_store_id: nil)
      new.call(code: code, expected_store_id: expected_store_id)
    end

    def call(code:, expected_store_id: nil)
      oauth = Jumpseller::OAuth.new
      tokens = oauth.exchange_code(code)
      jumpseller_store_id = oauth.token_info(tokens.fetch("access_token"))["store_id"]
      raise Jumpseller::OAuth::Error, "token info has no store_id" if jumpseller_store_id.blank?
      raise OtherStore, "requested #{expected_store_id}, authorized #{jumpseller_store_id}" if expected_store_id.present? && expected_store_id.to_s != jumpseller_store_id.to_s

      store = Store.create_or_find_by!(jumpseller_store_id: jumpseller_store_id) { |new_store| new_store.installed_at = Time.current }
      store.installed_at = Time.current unless store.installed?
      store.installation_id = SecureRandom.uuid unless store.installed? && store.installation_id.present?
      store.uninstalled_at = nil
      store.authorized_at = Time.current
      store.save_tokens!(tokens)
      store.sync_store_info!
      sync_webhooks_later(store)
      store
    end

    private

    def sync_webhooks_later(store)
      store.sync_webhooks_later(force: true) || Rails.logger.warn("[install] could not queue the webhook sync for store #{store.code}")
    rescue StandardError => e
      Rails.logger.warn("[install] could not queue the webhook sync for store #{store.code}: #{e.class}: #{e.message}")
    end
  end
end
