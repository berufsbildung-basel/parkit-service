# frozen_string_literal: true

# Terms of Service: public page plus the accept/decline interstitial.
class TermsController < ApplicationController
  skip_before_action :authenticate_user!, only: :show
  skip_before_action :require_current_terms, raise: false

  def show; end
end
