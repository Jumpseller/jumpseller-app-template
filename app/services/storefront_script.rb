class StorefrontScript
  FILE = Rails.root.join("public/storefront.js")
  PATH = "/storefront.js"
  TEMPLATE = "layout"
  ELEMENT = "body"

  class Rejected < StandardError; end

  def self.url(app_url: Rails.configuration.x.jumpseller.app_url)
    "#{app_url}#{PATH}?v=#{Digest::SHA256.file(FILE).hexdigest.first(12)}"
  end

  attr_reader :url

  def initialize(store, url: self.class.url)
    @store = store
    @url = url
  end

  def installed_urls
    own_jsapps.pluck("url")
  end

  def install
    raise Rejected, "APP_URL must be a public HTTPS address, or storefronts can't load #{url}." unless url.start_with?("https://")

    @store.api.post("jsapps", app: { url: url, template: TEMPLATE, element: ELEMENT })
  rescue Jumpseller::ApiClient::BadRequest => error
    raise Rejected, validation_errors(error).to_sentence.presence || error.message
  end

  def remove
    own_jsapps.each do |jsapp|
      @store.api.delete("jsapps/#{jsapp.fetch('id')}")
    rescue Jumpseller::ApiClient::NotFound
      next
    end
  end

  private

  def own_jsapps
    jsapps.select { |jsapp| script_path?(jsapp["url"]) }
  end

  def script_path?(url)
    URI.parse(url.to_s).path.to_s.end_with?(PATH)
  rescue URI::InvalidURIError
    false
  end

  def jsapps
    @store.api.get("jsapps").map { |item| item.fetch("js_app") }
  rescue Jumpseller::ApiClient::NotFound
    []
  end

  def validation_errors(error)
    return [] unless error.body.is_a?(Hash)

    Array(error.body["errors"]).presence || Array(error.body["message"])
  end
end
