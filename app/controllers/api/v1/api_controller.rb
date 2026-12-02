# frozen_string_literal: true

module Api
  module V1
    # Base API controller
    class ApiController < Api::ApplicationController

      def has_error?(resource, attribute, error)
        resource.errors.details.include?(attribute) &&
          resource.errors.details[attribute].select { |e| e[:error] == error }.size.positive?
      end

      def render_json_validation_error(resource, status = :bad_request)
        render json: resource, status:, adapter: :json_api, serializer: ActiveModel::Serializers::JSON
      end

      def page_params
        params.permit(:page, :page_size)
      end
    end
  end
end
