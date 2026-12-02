# frozen_string_literal: true

require 'rails_helper'

# Fail-closed guard: an API key may do exactly what a policy clause grants it,
# nothing else. Adding a policy method that lets keys through by accident
# makes this spec fail.
RSpec.describe 'API key deny matrix', type: :model do
  let(:admin) do
    User.create!(username: 'admin-user', email: 'admin@example.com', first_name: 'Admin', last_name: 'User',
                 role: :admin)
  end
  let(:regular_user) do
    User.create!(username: 'regular-user', email: 'user@example.com', first_name: 'Regular', last_name: 'User')
  end
  let(:svc) do
    User.create!(username: 'svc-accounting', email: 'svc-accounting@service.parkit.invalid',
                 first_name: 'Service', last_name: 'Accounting', role: :service, billing_type: :exempt)
  end
  let(:full_key) do
    ApiKey.issue!(user: svc, name: 'full', scopes: ApiKey::SCOPES, expires_at: 1.day.from_now, created_by: admin)[0]
  end
  let(:empty_key) do
    ApiKey.issue!(user: svc, name: 'empty', scopes: [], expires_at: 1.day.from_now, created_by: admin)[0]
  end
  let(:full_ctx) { AuthContext.new(user: svc, api_key: full_key) }
  let(:empty_ctx) { AuthContext.new(user: svc, api_key: empty_key) }

  let(:parking_spot) { ParkingSpot.create!(number: 11) }
  let(:svc_vehicle) { Vehicle.create!(license_plate_number: 'SVC 1', make: 'VW', model: 'Up', user: svc) }
  let(:user_vehicle) { Vehicle.create!(license_plate_number: 'USR 1', make: 'VW', model: 'Up', user: regular_user) }

  def reservation_for(user, vehicle)
    date = Date.today + 7.days
    r = Reservation.new(date:, vehicle:, parking_spot:, user:, half_day: false, am: false,
                        start_time: date.beginning_of_day + 8.hours, end_time: date.beginning_of_day + 17.hours)
    r.save!(validate: false)
    r
  end

  def records
    {
      UserPolicy => [admin, regular_user, svc],
      ParkingSpotPolicy => [parking_spot],
      VehiclePolicy => [svc_vehicle, user_vehicle, Vehicle.new(user: svc)],
      ReservationPolicy => [reservation_for(svc, svc_vehicle), reservation_for(regular_user, user_vehicle)],
      InvoicePolicy => [Invoice.new(user: regular_user)],
      BillingPeriodPolicy => [BillingPeriod.new],
      ApiKeyPolicy => [ApiKey.new]
    }
  end

  def queries(policy_class)
    policy_class.public_instance_methods(true).grep(/\?\z/) - Object.public_instance_methods
  end

  # [policy, query] => predicate on the record for which a full key is allowed
  let(:allowed_for_full_key) do
    {
      [UserPolicy, :show?] => ->(_record) { true },
      [UserPolicy, :disable?] => ->(record) { record == regular_user }
    }
  end

  it 'denies a key without scopes everything' do
    records.each do |policy_class, recs|
      recs.each do |record|
        queries(policy_class).each do |query|
          result = policy_class.new(empty_ctx, record).public_send(query)
          expect(result).to be(false), "#{policy_class}##{query} on #{record.class} allowed a key without scopes"
        end
      end
    end
  end

  it 'allows a full key only what is granted explicitly' do
    records.each do |policy_class, recs|
      recs.each do |record|
        queries(policy_class).each do |query|
          allowed = allowed_for_full_key[[policy_class, query]]&.call(record) || false
          result = policy_class.new(full_ctx, record).public_send(query)
          expect(result).to be(allowed),
                            "#{policy_class}##{query} on #{record.class} #{record.try(:username)}: " \
                            "expected #{allowed}, got #{result.inspect}"
        end
      end
    end
  end

  it 'scopes every model to nothing for a key, except users with users:read' do
    records # persist rows
    [ParkingSpot, Vehicle, Reservation, Invoice, BillingPeriod, ApiKey].each do |model|
      expect(Pundit.policy_scope!(full_ctx, model).to_a).to be_empty, "#{model} scope leaked to a key"
    end
    expect(Pundit.policy_scope!(empty_ctx, User).to_a).to be_empty
    expect(Pundit.policy_scope!(full_ctx, User).to_a).to include(admin, regular_user, svc)
  end

  it 'refuses any policy for a key whose user is not a service user' do
    key = full_key
    svc.update!(role: :admin)
    ctx = AuthContext.new(user: svc, api_key: key)

    records.each do |policy_class, recs|
      expect { policy_class.new(ctx, recs.first) }.to raise_error(Pundit::NotAuthorizedError), policy_class.name
      expect { policy_class::Scope.new(ctx, recs.first.class) }.to raise_error(Pundit::NotAuthorizedError)
    end
  end

  it 'keeps bare User actors working (sessions, existing specs)' do
    own = reservation_for(regular_user, user_vehicle)

    expect(UserPolicy.new(regular_user, regular_user).show?).to eq(true)
    expect(ReservationPolicy.new(regular_user, own).edit?).to eq(true)
    expect(ReservationPolicy::Scope.new(regular_user, Reservation).resolve).to contain_exactly(own)
    expect(VehiclePolicy.new(regular_user, Vehicle.new(user: regular_user)).create?).to eq(true)
  end

  it 'treats an AuthContext without a key like a session' do
    ctx = AuthContext.new(user: regular_user, api_key: nil)

    expect(UserPolicy.new(ctx, regular_user).show?).to eq(true)
    expect(ParkingSpotPolicy.new(ctx, parking_spot).today?).to eq(true)
  end
end
