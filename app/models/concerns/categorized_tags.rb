# frozen_string_literal: true

#  Copyright (c) 2025, Schweizer Alpen-Club. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

module CategorizedTags
  extend ActiveSupport::Concern

  included do
    before_validation :strip_name
  end

  def category
    self.class.parse_category(name)
  end

  def name_without_category
    self.class.parse_name_without_category(name)
  end

  private

  def strip_name
    self.name = self.class.strip(name)
  end

  module ClassMethods
    def grouped_by_category
      tags = order(:name).each_with_object({}) do |tag, h|
        category = tag.category
        h[category] ||= []
        h[category] << tag
      end
      order_categorized(tags)
    end

    def order_categorized(tags) # rubocop:todo Metrics/CyclomaticComplexity
      tags.to_a.sort do |a, b|
        if a[0] == :category_validation && b[0] == :other
          -1
        elsif %i[other category_validation].include?(a[0]) || a[0] > b[0]
          1
        elsif a[0] < b[0]
          -1
        else
          0
        end
      end
    end

    def parse_category(str)
      m = str.match(/^([^:]+):(.+)$/) if str.present?
      m ? m[1].strip.to_sym : :other
    end

    def parse_name_without_category(str)
      m = str.match(/^([^:]+):(.+)$/) if str.present?
      m ? m[2].strip : str.strip
    end

    def unknown_names(names)
      names = names.map { |name| strip(name.to_s) }.compact_blank.uniq(&:downcase)
      return [] if names.empty?

      existing = named_any(names).pluck(:name).map(&:downcase)
      names.reject { |name| existing.include?(name.downcase) }
    end

    def strip(str)
      c = parse_category(str)
      n = parse_name_without_category(str)
      (c == :other) ? n : "#{c}:#{n}"
    end
  end
end
