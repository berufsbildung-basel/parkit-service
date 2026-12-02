# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ApiKey, type: :model do
  include ActiveSupport::Testing::TimeHelpers

  let(:admin) do
    User.create!(username: 'admin-user', email: 'admin@example.com', first_name: 'Admin', last_name: 'User',
                 role: :admin)
  end
  let(:service_user) do
    User.create!(username: 'svc-accounting', email: 'svc-accounting@service.parkit.invalid',
                 first_name: 'Service', last_name: 'Accounting', role: :service, billing_type: :exempt)
  end

  def issue(scopes: %w[users:read users:disable], expires_at: 90.days.from_now)
    described_class.issue!(user: service_user, name: 'Accounting', scopes:, expires_at:, created_by: admin)
  end

  describe '.issue!' do
    it 'returns the key and a pk_svc_ token that is never stored' do
      key, token = issue

      expect(token).to start_with('pk_svc_')
      expect(token.length).to eq(7 + 43)
      expect(key.token_digest).to eq(described_class.digest(token))
      expect(key.token_digest).not_to eq(token)
      expect(key.token_prefix).to eq(token[0, 12])
      expect(described_class.where(token_digest: token)).to be_empty
    end

    it 'rejects scopes outside SCOPES' do
      expect { issue(scopes: %w[users:read admin:all]) }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end

  describe '.authenticate' do
    it 'finds an active key by its token' do
      key, token = issue

      expect(described_class.authenticate(token)).to eq(key)
    end

    it 'returns nil for unknown, nil and blank tokens' do
      issue

      expect(described_class.authenticate('nope')).to be_nil
      expect(described_class.authenticate(nil)).to be_nil
      expect(described_class.authenticate('')).to be_nil
    end

    it 'returns nil for a revoked key' do
      key, token = issue
      key.revoke!

      expect(described_class.authenticate(token)).to be_nil
    end

    it 'returns nil for an expired key' do
      _key, token = issue(expires_at: 1.minute.ago)

      expect(described_class.authenticate(token)).to be_nil
    end

    it 'returns nil when the service user is disabled' do
      _key, token = issue
      service_user.update!(disabled: true)

      expect(described_class.authenticate(token)).to be_nil
    end
  end

  describe '#grants?' do
    it 'is true only for scopes on the key' do
      key, = issue(scopes: %w[users:read])

      expect(key.grants?('users:read')).to eq(true)
      expect(key.grants?('users:disable')).to eq(false)
    end
  end

  describe '#touch_usage!' do
    it 'writes last use at most once per 5 minutes' do
      key, = issue

      freeze_time do
        key.touch_usage!('1.2.3.4')
        first = key.reload.last_used_at

        expect(first).to be_present
        expect(key.last_used_ip.to_s).to eq('1.2.3.4')

        travel 4.minutes
        key.touch_usage!('5.6.7.8')
        expect(key.reload.last_used_at).to eq(first)

        travel 2.minutes
        key.touch_usage!('5.6.7.8')
        expect(key.reload.last_used_at).to be > first
        expect(key.last_used_ip.to_s).to eq('5.6.7.8')
      end
    end
  end

  describe '#status' do
    it 'reports revoked over expired' do
      key, = issue(expires_at: 1.minute.ago)

      expect(key.status).to eq(:expired)
      key.revoke!
      expect(key.status).to eq(:revoked)
    end

    it 'reports active for a fresh key' do
      key, = issue

      expect(key.status).to eq(:active)
      expect(key.active?).to eq(true)
    end
  end

  describe 'service role' do
    it 'is appended to the role enum' do
      expect(User.roles['service']).to eq(4)
      expect(service_user).to be_service
      expect(service_user.can_manage_reservations?).to eq(false)
    end
  end

  describe 'role guard' do
    it 'rejects a key whose user is no longer a service user' do
      _key, token = issue
      service_user.update!(role: :admin)

      expect(described_class.authenticate(token)).to be_nil
    end
  end
end
