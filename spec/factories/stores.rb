FactoryBot.define do
  factory :store do
    sequence(:jumpseller_store_id) { |n| 1000 + n }
    sequence(:code) { |n| "store#{n}" }
    name { "Demo Store" }
    access_token { "valid-access-token" }
    refresh_token { "valid-refresh-token" }
    token_expires_at { 1.hour.from_now }
    scopes { "read_store read_hooks write_hooks read_products write_products read_orders read_customers read_jsapps write_jsapps" }
    installed_at { 1.day.ago }
    installation_id { SecureRandom.uuid }

    trait :expired_token do
      token_expires_at { 1.minute.ago }
    end

    trait :uninstalled do
      uninstalled_at { 1.hour.ago }
      installation_id { nil }
      access_token { nil }
      refresh_token { nil }
    end
  end

  factory :webhook do
    store
    event { "product_updated" }
    sequence(:jumpseller_hook_id) { |n| 500 + n }
  end

  factory :webhook_delivery do
    store
    sequence(:delivery_id) { SecureRandom.uuid }
    event { "product_updated" }
    payload { { "product" => { "id" => 1001, "name" => "Blue T-Shirt" } } }
  end
end
