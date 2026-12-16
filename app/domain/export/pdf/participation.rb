# frozen_string_literal: true

# Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
# hitobito and licensed under the Affero General Public License version 3
# or later. See the COPYING file at the top-level directory or at
# https://github.com/hitobito/hitobito.

module Export::Pdf
  module Participation
    class Runner
      def render(participation, viewer = participation.person, include_answers: true)
        pdf = Export::Pdf::Document.new.pdf
        pdf.font_size 9
        sections.each do |section|
          section.new(pdf, participation, viewer:, include_answers:).render
        end
        pdf.number_pages(I18n.t("event.participations.print.page_of_pages"),
          at: [0, 0],
          align: :right,
          size: 9)
        pdf.render
      end

      private

      def sections
        [Header, PersonAndEvent, Specifics, EventDetails, GeneralInformation, Confirmation]
      end
    end

    mattr_accessor :runner

    self.runner = Runner

    def self.render(participation, viewer = participation.person, **options)
      runner.new.render(participation, viewer, **options)
    end

    def self.filename(participation)
      parts = [participation.event.name, participation.person.full_name]
      "#{parts.join("-").parameterize(separator: "_")}.pdf"
    end
  end
end
