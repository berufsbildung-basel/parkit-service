# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API authentication', type: :request do
  let(:parking_spot) { ParkingSpot.create!(number: 7) }
  let(:owner) do
    User.create!(username: 'plate-owner', email: 'owner@example.com', first_name: 'Plate', last_name: 'Owner')
  end
  let(:vehicle) do
    Vehicle.create!(license_plate_number: 'BS 123456', make: 'VW', model: 'Golf', user: owner)
  end

  before do
    # Saved without validation so the spec does not depend on today's weekday
    Reservation.new(date: Date.today, vehicle:, parking_spot:, user: owner, half_day: false, am: false,
                    start_time: Date.today.beginning_of_day + 8.hours, end_time: Date.today.beginning_of_day + 17.hours)
               .save!(validate: false)
  end

  def errors
    JSON.parse(response.body).deep_symbolize_keys[:errors]
  end

  it 'rejects GET /parking_spots/today without login and leaks no plates' do
    get api_v1_parking_spots_today_url

    expect(response).to have_http_status(401)
    expect(errors[0][:title]).to eq('Authentication required')
    expect(response.body).not_to include('license_plate_number')
    expect(response.body).not_to include('BS 123456')
  end

  it 'rejects GET /parking_spots/availability without login and leaks no plates' do
    get api_v1_parking_spots_availability_url, params: { vehicle_id: vehicle.id, date: Date.today.to_s }

    expect(response).to have_http_status(401)
    expect(errors[0][:title]).to eq('Authentication required')
    expect(response.body).not_to include('license_plate_number')
  end
end
