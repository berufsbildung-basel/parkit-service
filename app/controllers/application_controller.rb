# frozen_string_literal: true

# Parent application controller
class ApplicationController < ActionController::Base

  protect_from_forgery with: :exception, prepend: true

  before_action :authenticate_user!
  before_action :require_current_terms

  def after_sign_in_path_for(resource)
    root_path
  end

  private

  # Signed-in users must explicitly accept the current Terms of Service.
  # Runs after authentication, so disabled/inactive users are handled as before.
  def require_current_terms
    return if devise_controller?
    return unless user_signed_in?
    return if current_user.terms_accepted?

    session[:terms_return_to] = request.fullpath if request.get? && !request.xhr?
    redirect_to accept_terms_path
  end
end
