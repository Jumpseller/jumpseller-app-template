module Jumpseller
  class ApiClient
    class Error < StandardError
      attr_reader :status, :body

      def initialize(message = nil, status: nil, body: nil)
        super(message)
        @status = status
        @body = body
      end
    end

    class BadRequest < Error; end
    class Unauthorized < Error; end
    class Forbidden < Error; end
    class PaymentRequired < Error; end
    class NotFound < Error; end
    class UnprocessableEntity < Error; end
    class RateLimited < Error; end
    class QuotaExceeded < RateLimited; end

    NETWORK_ERRORS = [ Timeout::Error, SocketError, SystemCallError, EOFError, IOError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, Zlib::Error, HTTParty::Error ].freeze
    PAGE_LIMIT = 100
    MAX_RATE_LIMIT_RETRIES = 3
    THROTTLE_MESSAGE = "Rate Limit Exceeded.".freeze
    THROTTLE_HEADERS = %w[jumpseller-persecondratelimit-remaining jumpseller-perminuteratelimit-remaining].freeze
    QUOTA_PATHS = %w[orders/search].freeze

    def initialize(store, config: Rails.configuration.x.jumpseller)
      @store = store
      @base_url = config.api_url
    end

    def get(path, query = {})
      request(:get, path, query: query)
    end

    def post(path, body)
      request(:post, path, body: body.to_json)
    end

    def put(path, body)
      request(:put, path, body: body.to_json)
    end

    def delete(path)
      request(:delete, path)
    end

    def each_page(path, query = {})
      return enum_for(:each_page, path, query) unless block_given?

      page = 1
      loop do
        items = get(path, query.merge(page: page, limit: PAGE_LIMIT))
        items.each { |item| yield item }
        break if items.size < PAGE_LIMIT

        page += 1
      end
    end

    private

    def request(method, path, query: nil, body: nil, force_refresh: false, auth_retried: false, rate_limit_retries: 0)
      raise ArgumentError, "Pass query parameters as a hash, not in the path: #{path}" if path.to_s.include?("?")

      url = "#{@base_url}/#{path.to_s.delete_prefix('/').delete_suffix('.json')}.json"
      response = begin
        HTTParty.send(method, url, query: query.presence, body: body, headers: headers(force_refresh: force_refresh), timeout: 20)
      rescue *NETWORK_ERRORS => e
        raise Error, "Jumpseller API #{method.upcase} #{path} failed: #{e.class}: #{e.message}"
      end
      throttle(response)

      case response.code
      when 200..299
        parsed = response.parsed_response
        raise Error.new("Jumpseller API #{method.upcase} #{path} returned a body that isn't JSON", status: response.code, body: nil) unless parsed.nil? || parsed.is_a?(Hash) || parsed.is_a?(Array)

        parsed
      when 401
        raise Unauthorized.new(error_message(response), status: 401, body: response.parsed_response) if auth_retried

        request(method, path, query: query, body: body, force_refresh: true, auth_retried: true, rate_limit_retries: rate_limit_retries)
      when 429
        raise QuotaExceeded.new(error_message(response), status: 429) if quota_exceeded?(path, response)
        raise RateLimited.new(error_message(response), status: 429) if rate_limit_retries >= MAX_RATE_LIMIT_RETRIES

        sleep(1)
        request(method, path, query: query, body: body, auth_retried: auth_retried, rate_limit_retries: rate_limit_retries + 1)
      else
        raise error_class(response.code).new(error_message(response), status: response.code, body: response.parsed_response)
      end
    end

    def headers(force_refresh:)
      {
        "Authorization" => "Bearer #{@store.fresh_access_token(force: force_refresh)}",
        "Content-Type" => "application/json",
        "Accept" => "application/json"
      }
    end

    def throttle(response)
      sleep(1) if response.headers["jumpseller-persecondratelimit-remaining"].to_s == "0"
    end

    def quota_exceeded?(path, response)
      QUOTA_PATHS.include?(path.to_s.delete_prefix("/").delete_suffix(".json")) &&
        !throttled?(response) &&
        !response.headers["content-type"].to_s.include?("html")
    end

    def throttled?(response)
      body = response.parsed_response
      return true if body.is_a?(Hash) && body["message"] == THROTTLE_MESSAGE

      THROTTLE_HEADERS.any? { |header| response.headers[header].to_s.start_with?("-") } || response.headers["jumpseller-bannedbyratelimit-reset"].present?
    end

    def error_class(status)
      case status
      when 400 then BadRequest
      when 402 then PaymentRequired
      when 403 then Forbidden
      when 404 then NotFound
      when 422 then UnprocessableEntity
      else Error
      end
    end

    def error_message(response)
      "Jumpseller API #{response.request.http_method::METHOD} #{response.request.path.path} returned HTTP #{response.code}"
    end
  end
end
