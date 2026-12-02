# frozen_string_literal: true

# Authorize access to vehicle resources
class VehiclePolicy < ApplicationPolicy
  # Scoped collection access
  class Scope < Scope
    def resolve
      if user.can_manage_reservations?
        scope.all
      else
        scope.where(user_id: user.id)
      end
    end
  end

  def edit?
    user.can_manage_reservations? or user.id == record.user_id
  end

  def update?
    edit?
  end

  def destroy?
    user.can_manage_reservations? or (user.id == record.user_id and record.reservations.empty?)
  end

  def new?
    edit?
  end

  # The new owner must be the user themselves unless they manage reservations.
  def create?
    user.can_manage_reservations? or user.id == record.user_id
  end

  def show?
    edit?
  end
end
