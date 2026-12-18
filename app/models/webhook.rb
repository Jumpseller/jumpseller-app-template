class Webhook < ApplicationRecord
  attribute :token, :string, default: -> { SecureRandom.hex(16) }
  encrypts :token

  belongs_to :store

  validates :event, presence: true
  validates :token, format: { with: /\A\h{32}\z/ }
end
