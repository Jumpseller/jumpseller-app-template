namespace :stores do
  desc "Re-register webhooks for every installed store, e.g. after adding a handler or changing APP_URL"
  task sync_webhooks: :environment do
    failed = []
    queued = Store.installed.find_each.count do |store|
      store.sync_webhooks_later(force: true) || failed << store.code
    rescue StandardError => e
      failed << "#{store.code} (#{e.class}: #{e.message})"
      false
    end
    puts "Queued a webhook sync for #{queued} store(s). The jobs process (bin/dev or bin/jobs) runs them."
    puts "Could not queue: #{failed.join(', ')}" if failed.any?
  end
end
