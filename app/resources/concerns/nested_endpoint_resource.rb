# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# Graphiti does not support path parameters. The parent id is registered as 1, which
# graphiti-openapi replaces with a path parameter in the API docs.
module NestedEndpointResource
  extend ActiveSupport::Concern

  class_methods do
    def nested_endpoint(parent, path, actions)
      primary_endpoint "#{parent}/1/#{path}", actions
    end

    def allow_request?(request_path, _params, action)
      endpoint[:actions].include?(action) &&
        request_path.split(".").first.match?(nested_path_pattern)
    end

    private

    def nested_path_pattern
      parent, path = endpoint[:full_path].to_s.split("/1/")
      %r{\A#{Regexp.escape(parent)}/[^/]+/#{Regexp.escape(path)}\z}
    end
  end
end
