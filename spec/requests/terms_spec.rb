# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Terms of Service', type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { User.create!(username: 'tos-user', email: 'tos@example.com', first_name: 'T', last_name: 'U') }

  describe 'GET /terms' do
    it 'is public and shows version and key terms' do
      get terms_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('PARKIT Terms of Service')
      expect(response.body).to include(Terms::CURRENT_VERSION)
      expect(response.body).to include('Verein Friends of Adobe Basel')
      expect(response.body).to include('CHF 5', 'CHF 10', 'CHF 15', 'CHF 30')
      expect(response.body).to include('first-come-first-served', '14 days', 'Bicycle parking', 'Fines',
                                       'CHF 20', 'If you reserve and do not show up, you pay')
      expect(response.body).not_to include('sharepoint', 'Parking Policy')
      expect(response.body).not_to match(/\bparkit\b(?!-support)/)
    end
  end

  describe 'links' do
    it 'is linked from the login page' do
      get new_user_session_path

      expect(response.body).to include(%(href="#{terms_path}"))
    end

    it 'is linked from the navigation, which no longer links the Parking Policy' do
      sign_in user
      get dashboard_path

      expect(response.body).to include(%(href="#{terms_path}"))
      expect(response.body).not_to include('New-Office-Parking-Policy')
    end
  end

  describe 'web gate', :enforce_terms do
    it 'redirects a user who has not accepted to the interstitial' do
      sign_in user
      get dashboard_path

      expect(response).to redirect_to(accept_terms_path)
    end

    it 'shows the interstitial with accept and decline' do
      sign_in user
      get accept_terms_path

      expect(response).to have_http_status(:ok)
      body = CGI.unescapeHTML(response.body)
      expect(body).to include("We've updated our Terms of Service")
      expect(body).to include('Accept', 'Decline')
      expect(body).to include('rules for using PARKIT', 'parking rules', 'account access')
      expect(body).not_to include('unpaid invoices')
      expect(body).not_to include('CHF')
    end

    it 'records acceptance and returns to the originally requested page' do
      sign_in user
      get dashboard_path
      post accept_terms_path

      expect(response).to redirect_to('/dashboard')
      user.reload
      expect(user.terms_version).to eq(Terms::CURRENT_VERSION)
      expect(user.terms_accepted_at).to be_present
    end

    it 'redirects to root after accepting when no page was requested' do
      sign_in user
      get accept_terms_path
      post accept_terms_path

      expect(response).to redirect_to(root_path)
    end

    it 'does not store a non-GET request as return path' do
      sign_in user
      post create_topup_invoice_user_path(user)
      post accept_terms_path

      expect(response).to redirect_to(root_path)
    end

    it 'logs out on decline without recording acceptance' do
      sign_in user
      post decline_terms_path

      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:notice]).to eq('You need to accept the Terms of Service to use PARKIT.')
      expect(user.reload.terms_version).to be_nil
      get dashboard_path
      expect(response).to redirect_to(new_user_session_path)
    end

    it 'lets an accepted user through' do
      user.accept_terms!
      sign_in user
      get dashboard_path

      expect(response).not_to redirect_to(accept_terms_path)
    end

    it 're-prompts after a version bump' do
      user.accept_terms!
      sign_in user
      stub_const('Terms::CURRENT_VERSION', '2027-01-01')
      get dashboard_path

      expect(response).to redirect_to(accept_terms_path)
    end

    it 'redirects an accepted user away from the interstitial' do
      user.accept_terms!
      sign_in user
      get accept_terms_path

      expect(response).to redirect_to(root_path)
    end

    it 'keeps the terms page and sign-out reachable' do
      sign_in user
      get terms_path
      expect(response).to have_http_status(:ok)

      delete destroy_user_session_path
      expect(response).not_to redirect_to(accept_terms_path)
    end

    it 'requires login for the interstitial' do
      get accept_terms_path

      expect(response).to redirect_to(new_user_session_path)
    end
  end
end
