- #  Copyright (c) 2012-2018, Schweizer Blasmusikverband. This file is part of
- #  hitobito and licensed under the Affero General Public License version 3
- #  or later. See the COPYING file at the top-level directory or at
- #  https://github.com/hitobito/hitobito.

app = window.App ||= {}

app.FilterAttribute = {
  remove: (e) ->
    $(e.target).closest('.filter_attribute_form').remove()
    e.preventDefault()

  add: (e) ->
    return if e.target.value == ''
    form = $('.filter_attribute_form_template').clone()

    app.FilterAttribute.duplicateAttributeForm(e, form)
    app.FilterAttribute.setAttributeNameTimestamp(form)
    app.FilterAttribute.enableForm(form)

  duplicateAttributeForm: (e, form) ->
    form.removeClass('filter_attribute_form_template')
    form.removeClass('d-none')
    form.find('.attribute_key_dropdown').val(e.target.value)
    form.find('.attribute_key_hidden_field').val(e.target.value)
    form.appendTo '#filter_attribute_forms'
    e.target.value = ''

  setAttributeNameTimestamp: (form) ->
    time = new Date().getTime()

    app.FilterAttribute.renameAttributeName(form.find('.attribute_key_hidden_field'), time)
    app.FilterAttribute.renameAttributeName(form.find('.attribute_constraint_dropdown'), time)
    app.FilterAttribute.renameAttributeName(form.find('.attribute_value_input'), time)

  renameAttributeName: (selector, time) ->
    regex = /\[\d{13}\]/
    selector.attr('name', selector.attr('name').replace(regex, "[#{time}]"))
    # jquery datepicker needs a unique id to function properly
    selector.attr('id', selector.attr('id').replace(/_\d{13}_/, "_#{time}_"))

  enableForm: (form) ->
    field = form.find('.attribute_key_hidden_field').attr('value')
    type  = form.closest('[data-types]').data('types')[field]

    form.find('option[value=greater], option[value=smaller]').remove() unless (type == 'integer')
    form.find('option[value=before], option[value=after]').remove() unless (type == 'date')
    form.find('option[value=match], option[value=not_match]').remove() unless (type == 'string')
    form.find('.attribute_key_hidden_field').removeAttr('disabled')
    form.find('.attribute_constraint_dropdown').removeAttr('disabled')
    Array.from(form.find('.attribute_value_input:not(.' + type + '_field)')).forEach((element) => element.remove(););
    # attribute types like i18n_enum share one field class across attributes;
    # the rendered variants are tagged with data-attr-key, keep the matching one
    form.find('.attribute_value_input[data-attr-key]').filter(->
      $(this).data('attrKey') != field).remove()
    form.find('.' + type + '_field').removeAttr('disabled')

  toggleValueVisibility: (e) ->
    input = $(e.target).closest(".filter_attribute_form").find(".attribute_value_input")

    if (e.target.value in ["blank", "not_blank"])
      input.addClass("invisible")
    else
      input.removeClass("invisible")
}

$(document).on('change', '#attribute_filter', app.FilterAttribute.add)
$(document).on('click', '.remove_filter_attribute', app.FilterAttribute.remove)
$(document).on('change', '.attribute_constraint_dropdown', app.FilterAttribute.toggleValueVisibility)
