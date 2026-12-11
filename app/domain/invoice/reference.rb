# frozen_string_literal: true

#  Copyright (c) 2012-2020, Die Mitte. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Invoice::Reference
  QR_ID_RANGE = (30_000..31_999)
  SEPARATOR_SUBSTITUTE = "ZZ"

  def self.create(invoice)
    new(invoice).create
  end

  def initialize(invoice)
    @invoice = invoice
  end

  def create
    if @invoice.qr_without_qr_iban?
      scor_reference
    else
      @invoice.esr_number.delete(" ")
    end
  end

  def scor_reference
    value = @invoice.sequence_number.tr(Invoice::SEQUENCE_NR_SEPARATOR, SEPARATOR_SUBSTITUTE)
    Invoice::ScorReference.create(value)
  end
end
