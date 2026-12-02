# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::ApiKeys', type: :request do
  include Devise::Test::IntegrationHelpers

  let(:admin) do
    User.create!(username: 'admin-user', email: 'admin@example.com', first_name: 'Admin', last_name: 'User',
                 role: :admin)
  end
  let(:facilities_user) do
    User.create!(username: 'facilities-user', email: 'facilities@example.com', first_name: 'Facilities',
                 last_name: 'User', role: :facilities)
  end
  let(:regular_user) do
    User.create!(username: 'regular-user', email: 'user@example.com', first_name: 'Regular', last_name: 'User')
  end
  let(:create_params) do
    { api_key: { name: 'Accounting', scopes: %w[users:read users:disable], expires_in_days: '90' } }
  end

  before { allow_any_instance_of(CashctrlClient).to receive(:ping).and_return(true) }

  [:facilities_user, :regular_user].each do |who|
    describe "as #{who}" do
      before { sign_in send(who) }

      it 'cannot list, create or revoke keys' do
        svc = User.create!(username: 'svc-x', email: 'svc-x@service.parkit.invalid', first_name: 'S', last_name: 'X',
                           role: :service, billing_type: :exempt)
        key, = ApiKey.issue!(user: svc, name: 'x', scopes: [], expires_at: 1.day.from_now, created_by: admin)

        get admin_api_keys_path
        expect(response).to redirect_to(root_path)

        get new_admin_api_key_path
        expect(response).to redirect_to(root_path)

        expect { post admin_api_keys_path, params: create_params }.not_to change(ApiKey, :count)
        expect(response).to redirect_to(root_path)

        delete admin_api_key_path(key)
        expect(key.reload.revoked_at).to be_nil
      end
    end
  end

  describe 'as admin' do
    before { sign_in admin }

    it 'renders the new form with Turbo disabled, so the one-time token page is shown' do
      get new_admin_api_key_path

      expect(response).to have_http_status(200)
      expect(response.body).to match(/<form[^>]*data-turbo="false"/)
    end

    it 'creates a service user and key and shows the token once' do
      post admin_api_keys_path, params: create_params

      expect(response).to have_http_status(200)
      token = response.body[/pk_svc_[1-9A-HJ-NP-Za-km-z]{43}/]
      expect(token).to be_present
      expect(response.body).to include('will not be shown again')
      expect(response.headers['Cache-Control']).to include('no-store')
      expect(response.body).to include('<meta name="turbo-cache-control" content="no-cache">')

      key = ApiKey.sole
      expect(ApiKey.authenticate(token)).to eq(key)
      expect(key.scopes).to eq(%w[users:read users:disable])
      expect(key.expires_at).to be_within(1.minute).of(90.days.from_now)
      expect(key.created_by).to eq(admin)
      expect(key.user).to have_attributes(role: 'service', billing_type: 'exempt', username: 'svc-accounting',
                                          email: 'svc-accounting@service.parkit.invalid', provider: nil, uid: nil)
      expect(flash.to_h.values.join).not_to include(token)
      expect(session.to_h.to_s).not_to include(token)
    end

    it 'lists keys with prefix and status, never the token' do
      post admin_api_keys_path, params: create_params
      token = response.body[/pk_svc_[1-9A-HJ-NP-Za-km-z]{43}/]

      get admin_api_keys_path

      expect(response).to have_http_status(200)
      expect(response.body).to include('Accounting', ApiKey.sole.token_prefix, 'active')
      expect(response.body).not_to include(token)
    end

    it 'revokes on destroy and keeps listing the key' do
      post admin_api_keys_path, params: create_params
      key = ApiKey.sole

      delete admin_api_key_path(key)

      expect(response).to redirect_to(admin_api_keys_path)
      expect(key.reload.revoked_at).to be_present
      get admin_api_keys_path
      expect(response.body).to include('revoked')
    end

    it 're-renders the form for an unknown scope without creating anything' do
      params = { api_key: { name: 'Bad', scopes: %w[admin:all], expires_in_days: '90' } }

      expect { post admin_api_keys_path, params: }.not_to change(User, :count)

      expect(response).to have_http_status(422)
      expect(ApiKey.count).to eq(0)
    end

    it 're-renders the form for a duplicate name without creating anything' do
      post admin_api_keys_path, params: create_params

      expect { post admin_api_keys_path, params: create_params }.not_to change(ApiKey, :count)
      expect(response).to have_http_status(422)
    end

    it 'rejects an expiry outside 30/90/365 days' do
      params = { api_key: { name: 'Long', scopes: %w[users:read], expires_in_days: '3650' } }

      expect { post admin_api_keys_path, params: }.not_to change(ApiKey, :count)
      expect(response).to have_http_status(422)
    end
  end
end
