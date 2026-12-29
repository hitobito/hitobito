// Copyright (c) 2026, Puzzle ITC. This file is part of
// hitobito and licensed under the Affero General Public License version 3
// or later. See the COPYING file at the top-level directory or at
// https://github.com/hitobito/hitobito

import { Controller } from "@hotwired/stimulus";

const HEX_COLOR = /^#[0-9a-fA-F]{6}$/;

export default class extends Controller {
  static targets = ["picker", "text"];

  connect() {
    this.textChanged();
  }

  pickerChanged() {
    this.textTarget.value = this.pickerTarget.value;
  }

  textChanged() {
    if (HEX_COLOR.test(this.textTarget.value)) {
      this.pickerTarget.value = this.textTarget.value;
    }
  }
}
