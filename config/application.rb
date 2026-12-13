require_relative 'boot'

require 'logger'
require 'rails/all'

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module BilancioFamiliare
  class Application < Rails::Application
    # Settings in config/environments/* take precedence over those specified here.
    # Application configuration should go into files in config/initializers
    # -- all .rb files in that directory are automatically loaded.
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1
    config.action_cable.mount_path = '/cable'
    config.i18n.default_locale = :it
    # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
    # the I18n.default_locale when a translation cannot be found).
    config.i18n.fallbacks = [I18n.default_locale]
    config.time_zone = "Rome"
    config.active_record.default_timezone = :local
    # no image variants are used anywhere: skip the image_processing dependency
    # (and its boot warning) instead of pulling imagemagick/vips into the image
    config.active_storage.variant_processor = :disabled
    config.bilancio = config_for(:bilancio)
  end
end
