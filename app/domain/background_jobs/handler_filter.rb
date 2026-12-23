#  Copyright (c) 2012-2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module BackgroundJobs
  # Masks the values of sensitive keys in the YAML handler of a delayed job.
  # The YAML is only parsed into nodes, so no serialized object gets instantiated.
  class HandlerFilter
    MASK = ActiveSupport::ParameterFilter::FILTERED
    MAIL_KEYS = [/\Amessage\z/]

    def initialize(filter_parameters = Rails.application.config.filter_parameters)
      @parameter_filter = ActiveSupport::ParameterFilter.new(filter_parameters + MAIL_KEYS)
    end

    def filter(handler)
      stream = Psych.parse_stream(handler)
      stream.grep(Psych::Nodes::Mapping).each { |mapping| mask_sensitive_values(mapping) }
      stream.to_yaml
    rescue Psych::SyntaxError
      MASK
    end

    private

    def mask_sensitive_values(mapping)
      pairs = mapping.children.each_slice(2).map do |key, value|
        [key, sensitive?(key) ? masked_value : value]
      end
      mapping.children.replace(pairs.flatten(1))
    end

    def sensitive?(key)
      key.is_a?(Psych::Nodes::Scalar) && filtered_by_rails?(key.value)
    end

    def filtered_by_rails?(name)
      @parameter_filter.filter_param(name, nil) == MASK
    end

    def masked_value
      Psych::Nodes::Scalar.new(MASK, nil, nil, false, true)
    end
  end
end
