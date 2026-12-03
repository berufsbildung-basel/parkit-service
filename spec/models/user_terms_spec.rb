# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'User terms acceptance', :enforce_terms do
  let(:user) { User.create!(username: 'tos-user', email: 'tos@example.com', first_name: 'T', last_name: 'U') }

  it 'has not accepted the terms initially' do
    expect(user.terms_accepted?).to be(false)
  end

  it 'records version and time on accept_terms!' do
    user.accept_terms!
    user.reload
    expect(user.terms_version).to eq(Terms::CURRENT_VERSION)
    expect(user.terms_accepted_at).to be_within(5.seconds).of(Time.current)
    expect(user.terms_accepted?).to be(true)
  end

  it 'is not accepted when the stored version differs from the current one' do
    user.update!(terms_version: '2020-01-01', terms_accepted_at: 1.year.ago)
    expect(user.terms_accepted?).to be(false)
  end

  it 'exempts service users, which cannot log in to accept' do
    svc = User.create!(username: 'svc', email: 'svc@service.parkit.invalid', first_name: 'S', last_name: 'V',
                       role: :service)
    expect(svc.terms_accepted?).to be(true)
  end
end
