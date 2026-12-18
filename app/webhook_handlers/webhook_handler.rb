class WebhookHandler
  DIRECTORY = Rails.root.join("app/webhook_handlers")

  def self.events
    return find_events if Rails.application.config.enable_reloading

    @events ||= find_events
  end

  def self.find_events
    DIRECTORY.glob("*_handler.rb").map { |file| file.basename(".rb").to_s.delete_suffix("_handler") }.excluding("webhook").sort.freeze
  end

  def self.for(event)
    "#{event.camelize}Handler".constantize if events.include?(event)
  end

  attr_reader :store, :payload

  def initialize(store, payload)
    @store = store
    @payload = payload
  end

  def call
    raise NotImplementedError, "#{self.class.name} must implement #call"
  end
end
