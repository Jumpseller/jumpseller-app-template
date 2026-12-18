class SyncWebhooksJob < ApplicationJob
  CONFLICT_HINT = ". Another app installed on this store may already use this URL for the event; give each Partners app its own APP_URL.".freeze

  queue_as :default
  limits_concurrency to: 1, key: ->(store) { store }

  def perform(store)
    return unless store.installed?

    url = Rails.configuration.x.jumpseller.webhooks_url
    events = WebhookHandler.events
    remote_hooks = store.api.get("hooks").map { |item| item.fetch("hook") }

    failures = events.index_with do |event|
      register(store, event, url, remote_hooks)
      nil
    rescue Jumpseller::ApiClient::Error => e
      Rails.logger.warn("[webhooks] could not register #{event} for store #{store.code}: #{e.message}#{CONFLICT_HINT if e.status == 400}")
      e
    end.compact

    kept_ids = store.webhooks.where(event: events).pluck(:jumpseller_hook_id)
    remote_hooks.each do |hook|
      next if kept_ids.include?(hook["id"]) || failures.key?(hook["event"])

      store.api.delete("hooks/#{hook['id']}")
    rescue Jumpseller::ApiClient::NotFound
      next
    end
    store.webhooks.where.not(event: events).destroy_all

    raise failures.values.first if failures.any?
  end

  private

  def register(store, event, url, remote_hooks)
    webhook = store.webhooks.create_or_find_by!(event: event)
    candidates = remote_hooks.select { |hook| hook["event"] == event }
    remote_hook = candidates.find { |hook| hook["id"] == webhook.jumpseller_hook_id } ||
      candidates.find { |hook| hook["url"] == url } || candidates.first
    return if remote_hook && webhook.jumpseller_hook_id == remote_hook["id"] && remote_hook["url"] == url

    body = { hook: { event: event, url: url, token: webhook.token } }
    hook_id = if remote_hook
      store.api.put("hooks/#{remote_hook['id']}", body)
      remote_hook["id"]
    else
      store.api.post("hooks", body).fetch("hook").fetch("id")
    end
    webhook.update!(jumpseller_hook_id: hook_id)
  end
end
