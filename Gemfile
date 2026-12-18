source "https://rubygems.org"

gem "rails", "~> 8.1.4", ">= 8.1.4.1"
gem "propshaft"
gem "sqlite3", ">= 2.1"
gem "puma", ">= 5.0"
gem "jsbundling-rails"
gem "solid_cache"
gem "solid_queue"
gem "bootsnap", require: false
gem "httparty"
gem "tzinfo-data", platforms: %i[windows jruby]

group :development, :test do
  gem "dotenv"
  gem "debug", platforms: %i[mri windows], require: "debug/prelude"
  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
  gem "rspec-rails"
  gem "factory_bot_rails"
end

group :development do
  gem "foreman", require: false
  gem "web-console"
end

group :test do
  gem "webmock"
end
