# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "date"
require "yaml"
require_relative "config"

module Transifex
  # Uploads translations committed in the repository to Transifex (rake tx:push_translations).
  #
  # The Transifex GitHub integration only imports translation files for languages without any
  # translations in Transifex. Otherwise it ignores translations committed in the repository
  # and overwrites them with the next sync (ADR-013). This uploads the translations of single
  # keys via the API, but only real ones: values equal to the german source are skipped, they
  # are the placeholders of --mode sourceastranslation.
  class TranslationPush
    PLURAL_KEYS = %w[zero one two few many other].freeze

    Change = Struct.new(:language, :key, :translation_id, :strings, :current, keyword_init: true)

    def initialize(api:, out: $stdout)
      @api = api
      @out = out
    end

    # Returns the changes, uploads them if apply is true.
    def run(apply: false)
      changes = Config.existing_slugs.flat_map do |source_file, slug|
        resource_changes("o:#{Config::ORGANIZATION}:p:#{Config.project}:r:#{slug}", source_file)
      end
      report(changes)
      @api.update(changes) if apply && changes.any?
      changes
    end

    private

    def resource_changes(resource_id, source_file)
      source = flatten(load_locale(source_file))
      string_ids = @api.string_ids(resource_id)
      translation_files(source_file).flat_map do |language, file|
        translations = @api.translations(resource_id, language)
        flatten(load_locale(file)).filter_map do |key, value|
          change(language, key, value, source[key], string_ids[key], translations)
        end
      end
    end

    def change(language, key, value, source, string_id, translations)
      return if source.nil? || value == source # unknown key or german placeholder

      translation_id, current = translations[string_id]
      return skip(language, key, string_id ? "language" : "key") unless translation_id

      strings = strings_of(value)
      Change.new(language:, key:, translation_id:, strings:, current:) unless current == strings
    end

    # Transifex stores every translation as plural forms, singular ones as "other"
    def strings_of(value)
      value.is_a?(Hash) ? value : {"other" => value}
    end

    def skip(language, key, what)
      @out.puts("#{language} #{key}: #{what} not in Transifex yet, try again later")
      nil
    end

    def report(changes)
      @out.puts("No translations to upload.") if changes.empty?
      changes.each do |change|
        @out.puts("#{change.language} #{change.key}: " \
          "#{change.current.inspect} -> #{change.strings.inspect}")
      end
    end

    # language => file of the translations of this source file
    def translation_files(source_file)
      prefix = source_file.delete_suffix("de.yml")
      Dir.glob(File.join("config", "locales", "*.yml")).filter_map do |file|
        next if !file.start_with?(prefix) || file == source_file

        language = file.delete_prefix(prefix).delete_suffix(".yml")
        [language, file] unless language.include?(".")
      end.to_h
    end

    def load_locale(file)
      locale = YAML.safe_load_file(file, permitted_classes: [Symbol, Date], aliases: true)
      locale&.values&.first || {}
    end

    # {"a" => {"b" => "x"}} => {"a.b" => "x"}, plurals stay a hash, other values are ignored
    def flatten(hash, prefix = nil)
      hash.each_with_object({}) do |(key, value), flat|
        path = [prefix, key].compact.join(".")
        if plural?(value) || value.is_a?(String)
          flat[path] = value
        elsif value.is_a?(Hash)
          flat.merge!(flatten(value, path))
        end
      end
    end

    def plural?(value)
      value.is_a?(Hash) && value.any? && (value.keys.map(&:to_s) - PLURAL_KEYS).empty? &&
        value.values.all?(String)
    end
  end
end
