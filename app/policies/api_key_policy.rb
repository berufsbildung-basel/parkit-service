# frozen_string_literal: true

# API keys are managed by admins only. Admin::BaseController lets facilities
# in, so this policy is the real gate.
class ApiKeyPolicy < ApplicationPolicy
  # Scoped collection access
  class Scope < Scope
    def resolve
      user.admin? ? scope.all : scope.none
    end
  end

  def index?
    user.admin?
  end

  def create?
    user.admin?
  end

  def destroy?
    user.admin?
  end
end
