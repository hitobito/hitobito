# frozen_string_literal: true

#  Copyright (c) 2012-2020, Die Mitte. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class FailureMailer < ApplicationMailer
  CONTENT_BULK_MAIL_TOO_BIG_NOTIFICATION = "bulk_mail_failure_notification"

  def validation_checks(sender_email, subject)
    @subject = subject
    compose(sender_email, CONTENT_BULK_MAIL_TOO_BIG_NOTIFICATION)
  end

  def placeholder_subject
    @subject
  end
end
