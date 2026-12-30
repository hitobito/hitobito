# frozen_string_literal: true

#  Copyright (c) 2022-2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Event::ParticipationNotificationJob < BaseJob
  self.parameters = [:participation_id, :locale]

  delegate :event, to: :participation, private: true

  def initialize(participation)
    super()
    @participation_id = participation.id
  end

  def perform
    return unless participation # may have been deleted again
    return unless notify_contact?(event)

    LocaleSetter.with_locale(person: event.contact) do
      recipients.each { |recipient| send_notification(recipient) }
    end
  end

  private

  def recipients
    [event.contact]
  end

  def send_notification(recipient)
    Event::ParticipationMailer.notify_contact(participation, recipient).deliver_now
  rescue StandardError => exception
    # Log more explicitly here to help debugging NoMethodError
    Sentry.capture_exception(exception,
      logger: "participation_notification",
      extra: {event: event.attributes.to_s})
    raise exception
  end

  def notify_contact?(event)
    event.notify_contact_on_participations? &&
      event.contact.present? &&
      MailRelay::AddressList.new(event.contact).emails.any?
  end

  def participation
    @participation ||= Event::Participation.find(@participation_id)
  end
end
