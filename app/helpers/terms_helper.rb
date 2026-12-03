# frozen_string_literal: true

# Display of a user's Terms of Service acceptance. Reads the stored columns,
# not User#terms_accepted?, so it shows what was recorded.
module TermsHelper
  def terms_status(user)
    return 'Not required' if user.service?
    return 'Not accepted' if user.terms_version.blank?
    return "Outdated (accepted #{user.terms_version})" unless user.terms_version == Terms::CURRENT_VERSION

    "Accepted #{user.terms_accepted_at&.to_date&.iso8601 || user.terms_version}"
  end
end
