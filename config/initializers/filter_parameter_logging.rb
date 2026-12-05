# Be sure to restart your server when you modify this file.

# Configure sensitive parameters which will be filtered from the log file.
Rails.application.config.filter_parameters += [:password, :password_confirmation, :remember_token, :secret, :session, :cookie, :csrf, :footprintWKT, :delimited_text, :task_token]
