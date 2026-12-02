# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API key authentication', type: :request do
  include Devise::Test::IntegrationHelpers

  let(:admin) do
    User.create!(username: 'admin-user', email: 'admin@example.com', first_name: 'Admin', last_name: 'User',
                 role: :admin)
  end
  let(:svc) do
    User.create!(username: 'svc-accounting', email: 'svc-accounting@service.parkit.invalid',
                 first_name: 'Service', last_name: 'Accounting', role: :service, billing_type: :exempt)
  end
  let!(:regular_user) do
    User.create!(username: 'regular-user', email: 'user@example.com', first_name: 'Regular', last_name: 'User',
                 cashctrl_person_id: 4711)
  end

  def issue(scopes: ApiKey::SCOPES, expires_at: 90.days.from_now)
    ApiKey.issue!(user: svc, name: 'Accounting', scopes:, expires_at:, created_by: admin)
  end

  let(:key_and_token) { issue }
  let(:key) { key_and_token[0] }
  let(:token) { key_and_token[1] }

  def auth(value = token)
    { 'Authorization' => "Bearer #{value}" }
  end

  def json
    JSON.parse(response.body, symbolize_names: true)
  end

  def expect_401
    expect(response).to have_http_status(401)
    expect(json[:errors][0][:title]).to eq('Authentication required')
  end

  describe 'with a valid key' do
    it 'lists users including cashctrl_person_id' do
      get api_v1_users_url, headers: auth

      expect(response).to have_http_status(200)
      expect(response.body).to include('"cashctrl_person_id":4711')
    end

    it 'filters users by cashctrl_person_id' do
      get api_v1_users_url, params: { cashctrl_person_id: 4711 }, headers: auth

      expect(response).to have_http_status(200)
      expect(response.body).to include(regular_user.id)
      expect(response.body).not_to include(admin.id)
    end

    it 'returns no users for an unknown cashctrl_person_id' do
      admin # make sure there are other users
      get api_v1_users_url, params: { cashctrl_person_id: 999_999 }, headers: auth

      expect(response).to have_http_status(200)
      expect(response.body).not_to include(regular_user.id)
      expect(response.body).not_to include(admin.id)
    end

    it 'disables a plain user' do
      put api_v1_user_disable_url(regular_user.id), headers: auth

      expect(response).to have_http_status(200)
      expect(regular_user.reload.disabled?).to eq(true)
    end

    it 'cannot disable an admin' do
      put api_v1_user_disable_url(admin.id), headers: auth

      expect(response).to have_http_status(403)
      expect(admin.reload.disabled?).to eq(false)
    end

    it 'cannot enable or change roles' do
      regular_user.update!(disabled: true)

      put api_v1_user_enable_url(regular_user.id), headers: auth
      expect(response).to have_http_status(403)
      expect(json[:errors][0][:title]).to eq('Not authorized')

      put api_v1_user_change_role_url(regular_user.id), params: { role: 'admin' }, headers: auth
      expect(response).to have_http_status(403)
      expect(regular_user.reload.role).to eq('user')
    end

    it 'cannot read today\'s parking spots' do
      get api_v1_parking_spots_today_url, headers: auth

      expect(response).to have_http_status(403)
    end

    it 'records last use' do
      get api_v1_users_url, headers: auth

      expect(key.reload.last_used_at).to be_present
    end
  end

  it 'forbids disable with only users:read' do
    _key, read_token = issue(scopes: %w[users:read])

    put api_v1_user_disable_url(regular_user.id), headers: auth(read_token)

    expect(response).to have_http_status(403)
    expect(regular_user.reload.disabled?).to eq(false)
  end

  it 'accepts the bearer scheme in any case' do
    get api_v1_users_url, headers: { 'Authorization' => "bearer #{token}" }

    expect(response).to have_http_status(200)
  end

  it 'rejects a key whose user was promoted out of the service role' do
    token
    svc.update!(role: :admin)
    get api_v1_users_url, headers: auth

    expect_401
  end

  describe 'service users and sessions' do
    it 'cannot sign in with a password' do
      svc.update!(password: 'service-pass-123')
      post user_session_path, params: { user: { email: svc.email, password: 'service-pass-123' } }

      get api_v1_user_url(svc.id)
      expect(response).to have_http_status(401)
    end
  end

  describe 'rejects with 401' do
    it 'an unknown key' do
      get api_v1_users_url, headers: auth('pk_svc_unknown')
      expect_401
    end

    it 'a revoked key' do
      key.revoke!
      get api_v1_users_url, headers: auth
      expect_401
    end

    it 'an expired key' do
      _key, expired = issue(expires_at: 1.minute.ago)
      get api_v1_users_url, headers: auth(expired)
      expect_401
    end

    it 'a key whose service user is disabled' do
      token
      svc.update!(disabled: true)
      get api_v1_users_url, headers: auth
      expect_401
    end

    it 'an empty bearer' do
      get api_v1_users_url, headers: { 'Authorization' => 'Bearer ' }
      expect_401
    end

    it 'another auth scheme' do
      get api_v1_users_url, headers: { 'Authorization' => 'Basic YWJjOmRlZg==' }
      expect_401
    end

    it 'a token in the query string' do
      get api_v1_users_url, params: { token: }
      expect_401
    end

    it 'a bad bearer even with a valid session' do
      sign_in admin
      get api_v1_users_url, headers: auth('pk_svc_unknown')
      expect_401
    end
  end

  it 'still accepts a session without an Authorization header' do
    sign_in admin
    get api_v1_users_url

    expect(response).to have_http_status(200)
  end

  describe 'cashctrl_person_id filter edge cases' do
    it 'returns no users for a blank value' do
      get api_v1_users_url, params: { cashctrl_person_id: '' }, headers: auth

      expect(response).to have_http_status(200)
      expect(response.body).not_to include(regular_user.id)
    end

    it 'returns no users for a non-integer value' do
      regular_user.update!(cashctrl_person_id: 12)

      get api_v1_users_url, params: { cashctrl_person_id: '12abc' }, headers: auth

      expect(response).to have_http_status(200)
      expect(response.body).not_to include(regular_user.id)
    end
  end
end
