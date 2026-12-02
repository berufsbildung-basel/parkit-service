# frozen_string_literal: true

require 'rails_helper'

# The API must not allow what the web UI refuses.
RSpec.describe 'API parity with the web UI', type: :request do
  let(:me) { User.create!(username: 'me', email: 'me@example.com', first_name: 'Me', last_name: 'User') }
  let(:other) { User.create!(username: 'other', email: 'other@example.com', first_name: 'Other', last_name: 'User') }
  let(:admin) do
    User.create!(username: 'admin-user', email: 'admin@example.com', first_name: 'Admin', last_name: 'User',
                 role: :admin)
  end
  let(:my_vehicle) { Vehicle.create!(license_plate_number: 'BS 1', make: 'VW', model: 'Golf', user: me) }
  let(:other_vehicle) { Vehicle.create!(license_plate_number: 'BS 2', make: 'VW', model: 'Polo', user: other) }
  let(:parking_spot) { ParkingSpot.create!(number: 9) }

  def reservation_on(date)
    r = Reservation.new(date:, vehicle: my_vehicle, parking_spot:, user: me, half_day: false, am: false,
                        start_time: date.beginning_of_day + 8.hours, end_time: date.beginning_of_day + 17.hours)
    r.save!(validate: false)
    r
  end

  def json
    JSON.parse(response.body, symbolize_names: true)
  end

  describe 'PUT /api/v1/reservations/:id/cancel' do
    let(:past) { reservation_on(Date.today - 3.days) }
    let(:future) { reservation_on(Date.today + 3.days) }

    it 'refuses a regular user cancelling a past reservation' do
      login(me)
      put api_v1_reservation_cancel_url(past.id)

      expect(response).to have_http_status(422)
      expect(json[:errors][0][:code]).to eq(40112)
      expect(past.reload.cancelled?).to eq(false)
    end

    it 'lets a regular user cancel a future reservation and records who did it' do
      login(me)
      put api_v1_reservation_cancel_url(future.id)

      expect(response).to have_http_status(200)
      expect(future.reload.cancelled?).to eq(true)
      expect(future.cancelled_by).to eq(me.id)
    end

    it 'lets an admin cancel a past reservation' do
      login(admin)
      put api_v1_reservation_cancel_url(past.id)

      expect(response).to have_http_status(200)
      expect(past.reload.cancelled?).to eq(true)
      expect(past.cancelled_by).to eq(admin.id)
    end
  end

  describe 'GET /api/v1/parking_spots/availability' do
    before { parking_spot }

    it 'refuses another user\'s vehicle without revealing that user\'s state' do
      other.update!(disabled: true)
      login(me)
      get api_v1_parking_spots_availability_url, params: { date: (Date.today + 3.days).to_s, vehicle_id: other_vehicle.id }

      expect(response).to have_http_status(403)
      expect(json[:errors][0][:code]).to eq(40312)
      expect(response.body).not_to include('disabled')
    end

    it 'still answers for an own vehicle' do
      login(me)
      get api_v1_parking_spots_availability_url, params: { date: (Date.today + 3.days).to_s, vehicle_id: my_vehicle.id }

      expect(response).to have_http_status(200)
    end

    it 'still answers for an admin checking another user\'s vehicle' do
      login(admin)
      get api_v1_parking_spots_availability_url, params: { date: (Date.today + 3.days).to_s, vehicle_id: other_vehicle.id }

      expect(response).to have_http_status(200)
    end
  end
end
