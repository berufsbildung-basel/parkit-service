# frozen_string_literal: true

# Authenticates API requests with `Authorization: Bearer <api key>` before the
# Devise session. A request that sends an Authorization header must
# authenticate with it: a bad key is a 401 even if a session cookie is present.
# No sign_in happens, so there is no session cookie and no trackable write.
module ApiKeyAuthenticatable
  extend ActiveSupport::Concern

  included do
    prepend_before_action :authenticate_api_key!
  end

  def current_api_key
    @current_api_key
  end

  def current_user
    return @current_api_key.user if @current_api_key

    super
  end

  def pundit_user
    AuthContext.new(user: current_user, api_key: @current_api_key)
  end

  private

  def authenticate_api_key!
    header = request.authorization
    return if header.blank?

    scheme, token = header.split(' ', 2)
    @current_api_key = ApiKey.authenticate(token&.strip) if scheme&.casecmp?('Bearer')
    return reject_api_key unless @current_api_key

    @current_api_key.touch_usage!(request.remote_ip)
    Rails.logger.info("api_key_id=#{@current_api_key.id} user_id=#{@current_api_key.user_id}")
  end

  def reject_api_key
    skip_authorization
    render_json_error :unauthorized, :authentication_required
  end

  def append_info_to_payload(payload)
    super
    payload[:api_key_id] = @current_api_key&.id
  end
end
