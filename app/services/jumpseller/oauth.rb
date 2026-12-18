module Jumpseller
  class OAuth
    class Error < StandardError; end
    class Unavailable < Error; end

    NETWORK_ERRORS = [ Timeout::Error, SocketError, SystemCallError, EOFError, IOError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, Zlib::Error, HTTParty::Error ].freeze

    def initialize(config = Rails.configuration.x.jumpseller)
      @config = config
    end

    def authorize_url(state:)
      query = {
        client_id: @config.app_id,
        redirect_uri: @config.redirect_uri,
        response_type: "code",
        scope: @config.scopes,
        state: state
      }
      "#{@config.accounts_url}/oauth/authorize?#{query.to_query}"
    end

    def exchange_code(code)
      token_request(grant_type: "authorization_code", code: code, redirect_uri: @config.redirect_uri)
    end

    def refresh(refresh_token)
      token_request(grant_type: "refresh_token", refresh_token: refresh_token)
    end

    def token_info(access_token)
      response = http(:get, "/oauth/token/info", headers: { "Authorization" => "Bearer #{access_token}", "Accept" => "application/json" })
      raise Unavailable, "token info failed with HTTP #{response.code}" if response.code >= 500 || !response.parsed_response.is_a?(Hash)
      raise Error, "token info failed with HTTP #{response.code}" unless response.success?

      response.parsed_response
    end

    private

    def token_request(params)
      response = http(
        :post, "/oauth/token",
        body: params.merge(client_id: @config.app_id, client_secret: @config.app_secret).to_json,
        headers: { "Content-Type" => "application/json", "Accept" => "application/json" }
      )
      tokens = response.parsed_response
      raise Unavailable, "#{params[:grant_type]} failed with HTTP #{response.code}" if response.code >= 500 || !tokens.is_a?(Hash)

      unless response.success? && tokens.is_a?(Hash) && tokens["access_token"].present? && tokens["expires_in"].present?
        raise Error, "#{params[:grant_type]} failed with HTTP #{response.code}: #{tokens.try(:dig, 'error')}"
      end

      tokens
    end

    def http(method, path, **options)
      HTTParty.send(method, "#{@config.accounts_url}#{path}", timeout: 15, **options)
    rescue *NETWORK_ERRORS => e
      raise Unavailable, "#{method.upcase} #{path} failed: #{e.class}: #{e.message}"
    end
  end
end
