# frozen_string_literal: true

# The base policy for all Pundit policies.
#
# The actor is either a User (browser session) or an AuthContext (API request,
# possibly authenticated with an API key). A key never inherits human rights:
# its service user passes no role check, own-record access is session-only, and
# whatever a key may do is granted by an explicit key_grants? clause.
class ApplicationPolicy
  # Shared by policies and scopes
  module Actor
    attr_reader :user, :api_key

    private

    def unpack_actor(actor)
      if actor.is_a?(AuthContext)
        @user = actor.user
        @api_key = actor.api_key
        # Policies still run role checks like user.admin?; a key must never
        # reach them with a non-service user behind it.
        raise Pundit::NotAuthorizedError, 'API key user is not a service user' if @api_key && !@user&.service?
      else
        @user = actor
        @api_key = nil
      end
    end

    def session?
      api_key.nil?
    end

    def key_grants?(scope)
      api_key.present? && api_key.grants?(scope)
    end

    def owner_of?(user_id)
      session? && user.id == user_id
    end
  end

  include Actor

  attr_reader :record

  def initialize(actor, record)
    unpack_actor(actor)
    @record = record
  end

  def index?
    false
  end

  def show?
    false
  end

  def create?
    false
  end

  def new?
    create?
  end

  def update?
    false
  end

  def edit?
    update?
  end

  def destroy?
    false
  end

  # The base scope policy
  class Scope
    include Actor

    def initialize(actor, scope)
      unpack_actor(actor)
      @scope = scope
    end

    def resolve
      raise NotImplementedError, "You must define #resolve in #{self.class}"
    end

    private

    attr_reader :scope
  end
end
