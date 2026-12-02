# frozen_string_literal: true

# Authorize access to user resources
class UserPolicy < ApplicationPolicy
  # Scoped collection access
  class Scope < Scope
    def resolve
      if user.can_manage_reservations?
        scope.all
      else
        scope.none
      end
    end
  end

  # Admin or the user themselves. Role, disabled and billing type are only
  # writable by admins: the controllers filter them out of non-admin params.
  def edit?
    user.admin? or user.id == record.id
  end

  def update?
    edit?
  end

  def create?
    edit?
  end

  # Changing role and enabling/disabling a user is admin-only.
  def manage?
    user.admin?
  end

  def show?
    user.can_manage_reservations? or user.id == record.id
  end

  def create_topup_invoice?
    user.can_manage_reservations?
  end

  def welcome?
    true
  end
end
