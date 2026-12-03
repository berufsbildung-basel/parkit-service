# frozen_string_literal: true

# Most specs are not about the Terms of Service gate: treat every user as
# having accepted the current terms unless the example is tagged :enforce_terms.
RSpec.configure do |config|
  config.before do |example|
    next if example.metadata[:enforce_terms]

    allow_any_instance_of(User).to receive(:terms_accepted?).and_return(true)
  end
end
