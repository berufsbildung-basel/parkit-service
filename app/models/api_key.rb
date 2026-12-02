# frozen_string_literal: true

# A revocable, expiring credential for a service user. Only an HMAC digest of
# the token is stored; the raw token is returned once by .issue!.
# What a key may do is decided in the Pundit policies (see ApplicationPolicy).
class ApiKey < ApplicationRecord
  SCOPES = %w[users:read users:disable].freeze
  KINDS = %w[service].freeze
  TOKEN_PREFIXES = { 'service' => 'pk_svc_' }.freeze
  USAGE_DEBOUNCE = 5.minutes

  belongs_to :user
  belongs_to :created_by, class_name: 'User'

  validates :name, :token_digest, :token_prefix, :expires_at, presence: true
  validates :kind, inclusion: { in: KINDS }
  validate :scopes_are_known

  scope :active, -> { where(revoked_at: nil).where('expires_at > ?', Time.current) }

  def self.issue!(user:, name:, scopes:, expires_at:, created_by:, kind: 'service')
    token = TOKEN_PREFIXES.fetch(kind) + SecureRandom.base58(43)
    key = create!(user:, name:, scopes:, expires_at:, created_by:, kind:,
                  token_digest: digest(token), token_prefix: token[0, 12])
    [key, token]
  end

  def self.authenticate(token)
    return nil if token.blank?

    key = active.includes(:user).find_by(token_digest: digest(token))
    # A key only ever acts as a service user: if someone changes the user's
    # role, the key stops working instead of inheriting that role's rights.
    return nil if key.nil? || key.user.disabled? || !key.user.service?

    key
  end

  def self.digest(token)
    OpenSSL::HMAC.hexdigest('SHA256', digest_secret, token)
  end

  def self.digest_secret
    Rails.application.key_generator.generate_key('parkit api key digest', 32)
  end

  def grants?(scope)
    scopes.include?(scope)
  end

  def revoke!
    update!(revoked_at: Time.current) if revoked_at.nil?
  end

  def revoked?
    revoked_at.present?
  end

  def expired?
    expires_at <= Time.current
  end

  def active?
    !revoked? && !expired?
  end

  def status
    return :revoked if revoked?
    return :expired if expired?

    :active
  end

  def touch_usage!(ip)
    return if last_used_at.present? && last_used_at > USAGE_DEBOUNCE.ago

    update_columns(last_used_at: Time.current, last_used_ip: ip)
  end

  private

  def scopes_are_known
    unknown = Array(scopes) - SCOPES
    errors.add(:scopes, "unknown: #{unknown.join(', ')}") if unknown.any?
  end
end
