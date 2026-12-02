# frozen_string_literal: true

# The Pundit actor for API requests: the authenticated user plus the API key
# used, or nil for a browser session.
AuthContext = Data.define(:user, :api_key)
