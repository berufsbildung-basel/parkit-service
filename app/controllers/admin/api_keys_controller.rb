# frozen_string_literal: true

module Admin
  # Create and revoke API keys for service users. The raw token is rendered
  # once in the create response and never stored, flashed or logged.
  class ApiKeysController < BaseController
    include Pundit::Authorization

    EXPIRY_DAYS = [30, 90, 365].freeze
    DEFAULT_EXPIRY_DAYS = 90

    after_action :verify_authorized, except: :index
    after_action :verify_policy_scoped, only: :index

    rescue_from Pundit::NotAuthorizedError do
      flash[:alert] = 'You are not authorized to access this page.'
      redirect_to root_path
    end

    def index
      authorize ApiKey
      @api_keys = policy_scope(ApiKey).includes(:user, :created_by).order(created_at: :desc)
    end

    def new
      authorize ApiKey
      @form = default_form
    end

    def create
      authorize ApiKey
      @form = form_params
      @api_key, @token = issue_with_service_user(@form)
      response.headers['Cache-Control'] = 'no-store'
    rescue ActiveRecord::RecordInvalid, ArgumentError => e
      @error = e.message
      render :new, status: :unprocessable_entity
    end

    def destroy
      api_key = ApiKey.find(params[:id])
      authorize api_key
      api_key.revoke!
      redirect_to admin_api_keys_path, notice: "API key #{api_key.name} revoked."
    end

    private

    def default_form
      { name: '', scopes: [], expires_in_days: DEFAULT_EXPIRY_DAYS }
    end

    def form_params
      permitted = params.require(:api_key).permit(:name, :expires_in_days, scopes: [])
      { name: permitted[:name].to_s.strip, scopes: Array(permitted[:scopes]).compact_blank,
        expires_in_days: permitted[:expires_in_days].to_i }
    end

    def issue_with_service_user(form)
      raise ArgumentError, 'Expiry must be 30, 90 or 365 days' unless EXPIRY_DAYS.include?(form[:expires_in_days])

      slug = form[:name].parameterize
      raise ArgumentError, 'Name is required' if slug.blank?

      ActiveRecord::Base.transaction do
        service_user = User.create!(role: :service, billing_type: :exempt, username: "svc-#{slug}",
                                    email: "svc-#{slug}@service.parkit.invalid",
                                    first_name: 'Service', last_name: form[:name])
        ApiKey.issue!(user: service_user, name: form[:name], scopes: form[:scopes],
                      expires_at: form[:expires_in_days].days.from_now, created_by: current_user)
      end
    end
  end
end
