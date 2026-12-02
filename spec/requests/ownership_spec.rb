# frozen_string_literal: true

require 'rails_helper'

# A regular user must not be able to put vehicles or reservations on
# another user's account, neither on create nor by changing user_id later.
RSpec.describe 'Ownership changes', type: :request do
  let(:me) { User.create!(username: 'me', email: 'me@example.com', first_name: 'Me', last_name: 'User') }
  let(:other) { User.create!(username: 'other', email: 'other@example.com', first_name: 'Other', last_name: 'User') }
  let(:my_vehicle) { Vehicle.create!(license_plate_number: 'BS 1', make: 'VW', model: 'Golf', user: me) }
  let(:other_vehicle) { Vehicle.create!(license_plate_number: 'BS 2', make: 'VW', model: 'Polo', user: other) }
  let(:parking_spot) { ParkingSpot.create!(number: 9) }
  let(:my_reservation) do
    date = Date.today + 7.days
    r = Reservation.new(date:, vehicle: my_vehicle, parking_spot:, user: me, half_day: false, am: false,
                        start_time: date.beginning_of_day + 8.hours, end_time: date.beginning_of_day + 17.hours)
    r.save!(validate: false)
    r
  end

  describe 'API' do
    before { login(me) }

    it 'forbids creating a vehicle for another user' do
      expect do
        post api_v1_vehicles_url, params: { user_id: other.id, license_plate_number: 'BS 3', make: 'VW', model: 'Up' }
      end.not_to change(Vehicle, :count)

      expect(response).to have_http_status(403)
    end

    it 'still allows creating a vehicle for oneself' do
      post api_v1_vehicles_url, params: { user_id: me.id, license_plate_number: 'BS 4', make: 'VW', model: 'Up' }

      expect(response).to have_http_status(201)
    end

    it 'forbids moving an own vehicle to another user' do
      put api_v1_vehicle_url(my_vehicle.id), params: { user_id: other.id }

      expect(response).to have_http_status(403)
      expect(my_vehicle.reload.user_id).to eq(me.id)
    end

    it 'forbids moving an own reservation to another user' do
      put api_v1_reservation_url(my_reservation.id), params: { user_id: other.id, vehicle_id: other_vehicle.id }

      expect(response).to have_http_status(403)
      expect(my_reservation.reload.user_id).to eq(me.id)
      expect(my_reservation.vehicle_id).to eq(my_vehicle.id)
    end
  end

  describe 'web' do
    include Devise::Test::IntegrationHelpers

    before { sign_in me }

    it 'forbids creating a vehicle for another user via /vehicles' do
      expect do
        post vehicles_path, params: { vehicle: { user_id: other.id, license_plate_number: 'BS 5', make: 'VW', model: 'Up' } }
      end.not_to change(Vehicle, :count)
    end

    it 'forbids creating a vehicle for another user via /users/:id/vehicles' do
      expect do
        post user_vehicles_path(other.id), params: { vehicle: { license_plate_number: 'BS 6', make: 'VW', model: 'Up' } }
      end.not_to change(Vehicle, :count)
    end

    it 'still allows creating a vehicle for oneself via /users/:id/vehicles' do
      expect do
        post user_vehicles_path(me.id), params: { vehicle: { license_plate_number: 'BS 7', make: 'VW', model: 'Up' } }
      end.to change(Vehicle, :count).by(1)
    end

    it 'forbids moving an own vehicle to another user' do
      patch vehicle_path(my_vehicle.id), params: { vehicle: { user_id: other.id } }

      expect(my_vehicle.reload.user_id).to eq(me.id)
    end
  end
end
