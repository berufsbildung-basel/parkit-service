# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Terms of Service', type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { User.create!(username: 'tos-user', email: 'tos@example.com', first_name: 'T', last_name: 'U') }

  describe 'GET /terms' do
    it 'is public and shows version and key terms' do
      get terms_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('parkit Terms of Service')
      expect(response.body).to include(Terms::CURRENT_VERSION)
      expect(response.body).to include('Verein Friends of Adobe Basel')
      expect(response.body).to include('CHF 5', 'CHF 10', 'CHF 15', 'CHF 30')
      expect(response.body).to include('Parking Policy')
    end
  end

  describe 'links' do
    it 'is linked from the login page' do
      get new_user_session_path

      expect(response.body).to include(%(href="#{terms_path}"))
    end

    it 'is linked from the navigation next to the Parking Policy link' do
      sign_in user
      get dashboard_path

      expect(response.body).to include(%(href="#{terms_path}"))
      expect(response.body).to include('Parking Policy')
    end
  end
end
