source "https://rubygems.org"

gem "rails", github: "rails/rails", branch: "main"
gem "bcrypt", "~> 3.1.7"
gem "bootsnap", ">= 1.24.1", require: false
gem "csv"
gem "devise", "~> 5.0"
gem "devise-two-factor", "~> 6.4.1"
gem "friendly_id", "~> 5.7"
gem "image_processing", "~> 2.0"
gem "importmap-rails"
gem "jbuilder"
gem "paper_trail-association_tracking"
gem "paper_trail"
gem "pg", "~> 1.1"
gem "propshaft"
gem "puma", ">= 7.1"
gem "pagy", "~> 43.8"
gem "pundit", "~> 2.5"
gem "rqrcode", "~> 3.2"
gem "ruby-vips", "~> 2.3", require: false
gem "rubyzip", require: "zip"
gem "solid_cable"
gem "solid_cache"
gem "solid_queue"
gem "mission_control-jobs", "~> 1.3"
gem "stimulus-rails"
gem "tailwindcss-rails"
gem "thruster", require: false
gem "turbo-rails"
gem "tzinfo-data", platforms: %i[ windows jruby ]

group :development, :test do
  gem "brakeman", require: false
  gem "bundler-audit", require: false
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "rubocop-rails-omakase", require: false
end

group :development do
  gem "kamal", require: false
  gem "web-console"
end

group :test do
  # Chrome 158+ rejects wildcard origins during reset. Remove the pin when Capybara releases this fix.
  gem "capybara", github: "teamcapybara/capybara", ref: "0a1a87bbcee0b1380e3aa547cabc062e35946fdb", require: false
  gem "selenium-webdriver", require: false
end
