var app;

window.App = window.App || {};
app = window.App;

app.AddressTypeahead = {
  update: (json_response) => {
    var data, form;
    data = JSON.parse(json_response);
    form = $(".address-input-fields").closest("form");
    app.AddressTypeahead.find_form_element(form, "zip_code").value = data.zip_code;
    app.AddressTypeahead.find_form_element(form, "town").value = data.town;
    app.AddressTypeahead.find_form_element(form, "housenumber").value = data.number || "";
    app.AddressTypeahead.find_form_element(form, "street").value = data.street;

    return data.street;
  },
  checkIfTypeaheadAvailable: (e) => {
    var addressField, form, typeaheadSupportedCountries;
    typeaheadSupportedCountries = JSON.parse(e.target.dataset.typeaheadSupportedCountries);
    form = $(".address-input-fields").closest("form");
    addressField = app.AddressTypeahead.find_form_element(form, "address");
    const typeaheadDisabled = !typeaheadSupportedCountries.includes(e.target.value);
    addressField.dataset.typeaheadDisabled = typeaheadDisabled;
    return typeaheadDisabled;
  },
  find_form_element: (form, field) => form[0].querySelector(`[name$="[${field}]"]`),
};

$(document).on("change", "#person_country", app.AddressTypeahead.checkIfTypeaheadAvailable);
