# frozen_string_literal: true

require 'rails_helper'

RSpec.describe TermsHelper, type: :helper do
  def user(attrs = {})
    User.new({ username: 'u', email: 'u@example.com', first_name: 'U', last_name: 'X' }.merge(attrs))
  end

  it 'shows the acceptance date for the current version' do
    expect(helper.terms_status(user(terms_version: Terms::CURRENT_VERSION,
                                    terms_accepted_at: Time.zone.local(2026, 12, 3, 10, 15))))
      .to eq('Accepted 2026-12-03')
  end

  it 'names an outdated version' do
    expect(helper.terms_status(user(terms_version: '2020-01-01', terms_accepted_at: Time.zone.local(2020, 1, 2))))
      .to eq('Outdated (accepted 2020-01-01)')
  end

  it 'says not accepted when the user never accepted' do
    expect(helper.terms_status(user)).to eq('Not accepted')
  end

  it 'says not required for a service user' do
    expect(helper.terms_status(user(role: :service))).to eq('Not required')
  end
end
