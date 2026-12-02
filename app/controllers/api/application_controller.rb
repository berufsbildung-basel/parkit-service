# frozen_string_literal: true

module Api
  # API base controller
  class ApplicationController < ActionController::API

    include Pundit::Authorization

    before_action :require_authentication, except: %i[today check_availability]

    after_action :verify_authorized, except: :index
    after_action :verify_policy_scoped, only: :index

    rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized

    def user_not_authorized(_exception)
      render_json_error :forbidden, :not_authorized
    end

    def render_json_error(status, error_code, extra = {})
      status = Rack::Utils::SYMBOL_TO_STATUS_CODE[status] if status.is_a? Symbol

      error = {
        title: I18n.t("error_messages.#{error_code}.title"),
        status:,
        code: I18n.t("error_messages.#{error_code}.code")
      }.merge(extra)

      detail = I18n.t("error_messages.#{error_code}.detail", default: '')
      error[:detail] = detail unless detail.empty?

      render json: { errors: [error] }, status:
    end

    private

    # Policies call methods like `user.admin?` unconditionally; without this
    # check an unauthenticated request crashes with a 500 (NoMethodError on
    # nil) instead of a clean 401.
    def require_authentication
      return if current_user

      skip_authorization
      render_json_error :unauthorized, :authentication_required
    end
  end
end
