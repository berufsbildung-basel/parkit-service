# frozen_string_literal: true

# Terms of Service: public page plus the accept/decline interstitial.
class TermsController < ApplicationController
  skip_before_action :authenticate_user!, only: :show
  skip_before_action :require_current_terms

  before_action :redirect_if_accepted, only: :interstitial

  def show; end

  def interstitial; end

  def accept
    current_user.accept_terms!
    redirect_to safe_return_path
  end

  def decline
    sign_out current_user
    flash[:notice] = 'You need to accept the Terms of Service to use PARKIT.'
    redirect_to new_user_session_path
  end

  private

  def redirect_if_accepted
    redirect_to root_path if current_user.terms_accepted?
  end

  # The page the user originally asked for; only local paths are honoured.
  def safe_return_path
    path = session.delete(:terms_return_to).to_s
    path.start_with?('/') && !path.start_with?('//', '/\\') ? path : root_path
  end
end
