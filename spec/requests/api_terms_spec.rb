# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API Terms of Service gate', type: :request, enforce_terms: true do
  include Devise::Test::IntegrationHelpers

  let(:user) { User.create!(username: 'tos-api', email: 'tos-api@example.com', first_name: 'T', last_name: 'A') }
  let(:admin) { User.create!(username: 'tos-admin', email: 'tos-admin@example.com', first_name: 'A', last_name: 'D', role: :admin) }
  let(:svc) do
    User.create!(username: 'svc-tos', email: 'svc-tos@service.parkit.invalid', first_name: 'S', last_name: 'V',
                 role: :service, billing_type: :exempt)
  end

  def json
    JSON.parse(response.body, symbolize_names: true)
  end

  it 'returns 403 terms_not_accepted for a session user who has not accepted' do
    sign_in user
    get api_v1_parking_spots_today_url

    expect(response).to have_http_status(403)
    expect(json[:errors][0][:code]).to eq(40_313)
    expect(json[:errors][0][:title]).to eq('Terms of Service not accepted')
  end

  it 'passes a session user who has accepted' do
    user.accept_terms!
    sign_in user
    get api_v1_parking_spots_today_url

    expect(response).not_to have_http_status(403)
  end

  it 'returns 403 again after a version bump' do
    user.accept_terms!
    sign_in user
    stub_const('Terms::CURRENT_VERSION', '2027-01-01')
    get api_v1_parking_spots_today_url

    expect(response).to have_http_status(403)
    expect(json[:errors][0][:code]).to eq(40_313)
  end

  it 'does not gate service-user API keys, which cannot accept terms' do
    _key, token = ApiKey.issue!(user: svc, name: 'Accounting', scopes: ApiKey::SCOPES,
                                expires_at: 90.days.from_now, created_by: admin)
    get api_v1_users_url, headers: { 'Authorization' => "Bearer #{token}" }

    expect(response).to have_http_status(200)
  end

  it 'still returns 401 for unauthenticated requests' do
    get api_v1_parking_spots_today_url

    expect(response).to have_http_status(401)
  end
end
