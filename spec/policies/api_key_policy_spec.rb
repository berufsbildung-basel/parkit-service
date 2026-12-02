# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ApiKeyPolicy, type: :model do
  let(:admin) do
    User.create!(username: 'admin-user', email: 'admin@example.com', first_name: 'Admin', last_name: 'User',
                 role: :admin)
  end
  let(:facilities_user) do
    User.create!(username: 'facilities-user', email: 'facilities@example.com', first_name: 'Facilities',
                 last_name: 'User', role: :facilities)
  end

  %i[index? new? create? destroy?].each do |query|
    it "#{query} permits admin only" do
      expect(described_class.new(admin, ApiKey).public_send(query)).to eql(true)
      expect(described_class.new(facilities_user, ApiKey).public_send(query)).to eql(false)
    end
  end

  it 'scopes to all keys for admin and none otherwise' do
    expect(described_class::Scope.new(admin, ApiKey).resolve.to_sql).to eq(ApiKey.all.to_sql)
    expect(described_class::Scope.new(facilities_user, ApiKey).resolve.to_a).to eq([])
  end
end
