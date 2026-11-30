# frozen_string_literal: true

#  Copyright (c) 2022-2026, Schweizer Wanderwege. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class JsonApiController < ActionController::API
  MEDIA_TYPE = "application/vnd.api+json"

  include GraphitiErrors

  rescue_from Exception do |e|
    # rescues and therefore skips error handling middleware
    handle_exception(e)

    # still notify of errors we have not handled explicitly
    unless registered_exception?(e)
      Airbrake.notify(e)
      Sentry.capture_exception(e)
    end
  end

  include ActionController::Cookies
  include Localizable
  include Authenticatable
  include SentryContext
  include PaperTrailed

  before_action :assert_media_type_json_api, only: [:update, :create]
  before_action :ensure_id_param_consistency, except: [:index, :create]
  before_action :ensure_no_id_param, only: [:create]
  before_action :authorize_index, only: :index
  before_action :authorize_create, only: :create
  before_action :authorize_entry, only: [:show, :update, :destroy]

  class JsonApiUnauthorized < StandardError; end

  class JsonApiInvalidMediaType < StandardError; end

  register_exception ActionController::BadRequest,
    status: 400,
    title: "Bad request"

  register_exception Graphiti::Errors::UnknownAttribute,
    status: 400,
    title: "Unsupported attribute parameter",
    message: ->(error) { "The attribute parameter is not supported." }

  register_exception Graphiti::Errors::UnsupportedOperator,
    status: 400,
    title: "Unsupported operator",
    message: ->(error) { "The operator is not supported: Message: #{error.message}" }

  [Graphiti::Errors::InvalidInclude, JSONAPI::IncludeDirective::InvalidKey].each do |error_class|
    register_exception error_class,
      status: 400,
      title: "Unsupported include parameter",
      message: ->(error) { "The include parameter is not supported." }
  end

  register_exception Graphiti::Errors::StatNotFound,
    status: 400,
    title: "Unsupported stat",
    message: ->(error) { "The stat is not supported: Message: #{error.message}" }

  register_exception Graphiti::Errors::InvalidAttributeAccess,
    status: 400,
    title: "Unsupported filter parameter",
    message: ->(error) { "The filter parameter is not supported. Message: #{error.message}" }

  register_exception Graphiti::Errors::TypecastFailed,
    status: 400,
    title: "Unsupported parameter value",
    message: ->(error) { "The parameter value is not supported. Message: #{error.message}" }

  register_exception CanCan::AccessDenied,
    status: 403,
    title: I18n.t("errors.403.title"),
    message: ->(error) { I18n.t("errors.403.explanation") }

  register_exception PersonResource::UpdateEmailNotAllowed,
    status: 403,
    title: I18n.t("errors.403.title"),
    message: ->(error) { I18n.t("errors.403.update_email.explanation") }

  register_exception JsonApiUnauthorized,
    status: 401,
    title: I18n.t("errors.401.title"),
    message: ->(error) { I18n.t("errors.401.explanation") }

  register_exception ActiveRecord::RecordNotFound,
    status: 404,
    title: I18n.t("errors.404.title"),
    message: ->(error) { I18n.t("errors.404.explanation") }

  register_exception Graphiti::Errors::RecordNotFound,
    status: 404,
    title: I18n.t("errors.404.title"),
    message: ->(error) { I18n.t("errors.404.explanation") }

  register_exception JsonApiInvalidMediaType,
    status: 415,
    title: "Invalid request format"

  register_exception Graphiti::Errors::UnsupportedPageSize,
    status: 422,
    title: I18n.t("errors.unsupported_page_size.title"),
    message: ->(error) {
               I18n.t("errors.unsupported_page_size.explanation",
                 size: error.instance_variable_get(:@size),
                 max: error.instance_variable_get(:@max))
             }

  def index
    resources = resource_class.all(params)
    render(jsonapi: resources)
  end

  def show
    resource = resource_class.find(params)
    render(jsonapi: resource)
  end

  def create
    resource = resource_class.build(params.except(:id))
    if resource.save
      render jsonapi: resource, status: :created
    else
      render jsonapi_errors: resource
    end
  end

  def update
    resource = resource_class.find(params)
    if resource.update_attributes
      render jsonapi: resource
    else
      render jsonapi_errors: resource
    end
  end

  def destroy
    resource = resource_class.find(params)
    if resource.destroy
      render jsonapi: {meta: {}}, status: :ok
    else
      render jsonapi_errors: resource
    end
  end

  def authenticate_person!(*)
    if user_session?
      super
    else
      raise JsonApiUnauthorized unless api_sign_in
    end
  end

  # Called from resource to engage readables if scope is allowed
  def current_scopes
    @current_scopes ||= if current_person
      ["api"]
    elsif current_service_token
      current_service_token.scopes
    elsif current_oauth_token
      current_oauth_token.scopes.map(&:to_s)
    else
      []
    end
  end

  private

  def user_session?
    person_signed_in?
  end

  # protecting from CSRF attacks
  def assert_media_type_json_api
    return if request.content_type == MEDIA_TYPE

    raise JsonApiInvalidMediaType
  end

  def resource_class
    @resource_class ||= [resource_name, "Resource"].join.constantize
  end

  def resource_name
    self.class.name
      .delete_prefix("JsonApi::")
      .delete_suffix("Controller")
      .underscore
      .singularize
      .camelize
  end

  def params
    # we don't need strong parameters for graphiti controllers
    super.permit!
  end

  def ensure_id_param_consistency
    # make sure both id params are the same
    # since we're checking permission based on
    # params :id
    data_id = params.dig(:data, :id).presence || return
    param_id = params[:id].presence || return

    raise ActionController::BadRequest if data_id.to_s != param_id.to_s
  end

  def ensure_no_id_param
    # make sure no id is passed in the payload
    errors = Graphiti::Util::SimpleErrors.new({})

    if params.dig(:data, :id).present?
      errors.add("data.id", :must_not_be_set,
        message: I18n.t("api.errors.resources.id_must_not_be_set"))
    end

    if params.dig(:data, :attributes, :id).present?
      errors.add("data.attributes.id", :must_not_be_set,
        message: I18n.t("api.errors.resources.id_must_not_be_set"))
    end

    raise Graphiti::Errors::InvalidRequest, errors if errors.count > 0
  end

  def authorize_index
    authorize!(:index, resource_class.model)
  end

  def authorize_create
    authorize!(:create, resource_class.model)
  end

  def authorize_entry
    authorize!(action_name.to_sym, entry)
  end

  def entry
    @entry ||= resource_class.model.find(params[:id])
  end
end
