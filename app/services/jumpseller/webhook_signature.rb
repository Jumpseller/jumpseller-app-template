module Jumpseller
  module WebhookSignature
    TOLERANCE = 5.minutes

    module_function

    def valid_delivery?(raw_body:, timestamp:, delivery_id:, signature:, secrets:)
      return false if timestamp.blank? || delivery_id.blank? || signature.blank?
      return false unless (Time.current.to_i - timestamp.to_i).abs <= TOLERANCE

      matches_any?("#{timestamp}.#{delivery_id}.#{raw_body}", signature, secrets)
    end

    def valid_body?(raw_body:, signature:, secrets:)
      return false if signature.blank?

      matches_any?(raw_body, signature, secrets)
    end

    def sign(payload, secret)
      Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", secret, payload))
    end

    def matches_any?(payload, signature, secrets)
      secrets.compact_blank.any? do |secret|
        ActiveSupport::SecurityUtils.secure_compare(sign(payload, secret), signature)
      end
    end
  end
end
