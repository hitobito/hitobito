// Copyright (c) 2026, Hitobito AG. This file is part of
// hitobito and licensed under the Affero General Public License version 3
// or later. See the COPYING file at the top-level directory or at
// https://github.com/hitobito/hitobito

import { Controller } from "@hotwired/stimulus";
import Sortable from "sortablejs";

export default class extends Controller {
  static targets = ["position"];

  connect() {
    this.sortable = Sortable.create(this.element, {
      handle: "[data-sortable-handle]",
      animation: 150,
      forceFallback: true,
      onStart: () => this.element.classList.add("sorting"),
      onEnd: () => {
        this.element.classList.remove("sorting");
        this.update();
      },
    });
  }

  disconnect() {
    this.sortable.destroy();
  }

  positionTargetConnected() {
    this.update();
  }

  update() {
    this.positionTargets.forEach((input, index) => {
      input.value = index + 1;
    });
  }
}
