## Building an event registration form

This guide is for developers of external websites that list hitobito events and let people register
for them without a hitobito login. The website talks to the [JSON:API](json_api.md) from its server
with a service token, builds the registration form from what the event asks for, and submits the
registration back to hitobito, where it becomes a normal participation of the event.

The flow has four steps:

1. [List the events open for registration](#step-1-list-the-events-open-for-registration)
2. [Load an event and build its form](#step-2-load-an-event-and-build-its-form)
3. [Submit the registration](#step-3-submit-the-registration)
4. [Show the outcome](#step-4-show-the-outcome)

Throughout this guide, the source of each piece of information is marked:

- **[API]** – read from the JSON:API at runtime
- **[hitobito]** – set up once by people working in hitobito, then passed to the integrator
- **[Integrator]** – not available from hitobito, the integrator provides it

### Before you start

None of the following can be read from the API. Obtain it before building the form.

| What | Source | Where to get it |
|---|---|---|
| URL of the hitobito instance | **[hitobito]** | The organisation using hitobito |
| Feature toggle `event.api_registrations` enabled | **[hitobito]** | Enabled in the settings of the instance or of its wagon. Without it, the scope below is not offered and registrations are refused |
| Service token | **[hitobito]** | A person with `layer_full` or `layer_and_below_full` permission creates it in hitobito on the layer that organises the events, tab "API-Keys", see [service accounts](service_accounts.md). It needs a write permission ("… schreiben" / `layer_full` or `layer_and_below_full`) and the scopes "Anlässe" (`events`) and "Personen an Anlässen anmelden" (`register_event_participations`). Registrations are only accepted for events of groups within the token's permission range |
| IDs of the groups whose events to list | **[hitobito]** | Shown in the group's URL in hitobito (`/groups/<id>`). Events of subgroups are only listed if their group ID is given too |
| Events accepting external registrations | **[hitobito]** | Event organisers enable "Externe Anmeldungen" on each event and set the application period, the contact details to ask for, and the questions |
| Keys of phone number categories | **[hitobito]** | Only needed to ask for numbers other than mobile numbers. An administrator finds them under "Einstellungen" → "Mitgliederverwaltung" → "Kontaktangaben-Kategorien", field "Schlüssel" of the phone number categories for people |
| Labels and input types of person fields, in all languages of the website | **[Integrator]** | The API returns field keys only, see [person fields](#person-fields) and [languages](#languages) |
| Texts shown after submitting | **[Integrator]** | See [step 4](#step-4-show-the-outcome) |
| Spam protection | **[Integrator]** | Captcha, honeypot field and rate limiting on the website. hitobito trusts requests made with the service token and does not throttle them |

> :bangbang: The service token must only be used on the website's server. Never send it to the browser
> or embed it in JavaScript: anyone holding it can register people and read the data its scopes allow.
> The browser talks to the website's server, which calls hitobito.

All requests send the token in the `X-Token` header and the JSON:API media type.

#### Languages

Send the language of the website's page as `?locale=` (e.g. `de`, `fr`) with every request,
otherwise hitobito answers in the instance's default language. Texts entered by the organisers are
returned in that language if they were translated, otherwise in another language of the instance.

| Text | Source |
|---|---|
| Event name, description, application conditions | **[API]** Translated |
| Event location and cost | **[API]** As entered, not translated |
| Questions and their choices | **[API]** Translated. Choices are submitted in the language they were loaded in |
| Titles of privacy policies | **[API]** Translated |
| Error messages | **[API]** Translated, see [validation errors](#validation-errors-422-unprocessable-entity) |
| Labels of person fields, e.g. "Vorname", "Prénom" | **[Integrator]** |
| Names of selectable values: genders, countries, languages | **[Integrator]** The API only knows the codes, see [person fields](#person-fields) |
| All other texts of the form and of the outcome | **[Integrator]** |

### Step 1: List the events open for registration

```curl
curl 'https://hitobito.example.com/api/events?filter[group_id]=12,13&filter[application_open]=true&include=dates&locale=de' \
  -H 'X-Token: <service token>' \
  -H 'Accept: application/vnd.api+json' \
  -H 'Content-Type: application/vnd.api+json'
```

- `filter[group_id]` restricts the list to the given groups. Always set it: the token can also read
  events with external registrations of other organisations and of groups outside its permission
  range. Only events with a group within the token's permission range accept registrations, all
  others are listed but refused with `403` when registering.
- `filter[application_open]=true` returns only events with external registrations enabled whose
  application period includes today.
- Further filters: `filter[type]` (`Event::Course` for courses, `null` for plain events), `filter[kind_id]`,
  `filter[kind_category_id]`, `filter[after_or_on]` and `filter[before_or_on]` (dates, `YYYY-MM-DD`).
- `include=dates` adds the dates of each event.
- The list is paginated: follow `links.next`, or set `page[size]`.

Response (shortened)

```json
{
  "data": [
    {
      "id": "95",
      "type": "events",
      "attributes": {
        "name": "Digitalisierung im Parlament",
        "description": "Halbtägige Veranstaltung …",
        "location": "Bundesplatz 3\n3011 Bern",
        "cost": null,
        "application_opening_at": null,
        "application_closing_at": "2026-12-10",
        "maximum_participants": 40,
        "external_applications": true,
        "external_application_possible": true,
        "places_available": true,
        "waiting_list_available": false
      },
      "relationships": {
        "dates": { "data": [{ "type": "dates", "id": "192" }] }
      }
    }
  ],
  "included": [
    {
      "id": "192",
      "type": "dates",
      "attributes": {
        "event_id": 95,
        "label": null,
        "location": null,
        "start_at": "2026-12-12T09:00:00+01:00",
        "finish_at": "2026-12-12T17:00:00+01:00"
      }
    }
  ]
}
```

Courses come with `"type": "courses"` and have additional attributes such as `state` and `number`.

What to show in the list:

| Information | Source | Attribute |
|---|---|---|
| Name, description, location, cost | **[API]** | `name`, `description` (plain text) or `description_html`, `location`, `cost` |
| Dates | **[API]** | `included` entries of type `dates`: `start_at`, `finish_at`, `label`, `location` |
| Registration deadline | **[API]** | `application_closing_at` |
| Whether registering is possible | **[API]** | `external_application_possible`: the authoritative answer, including rules of the hitobito instance (e.g. the state of a course). `filter[application_open]` only checks the period |
| Free places / waiting list | **[API]** | `places_available`, `waiting_list_available` |

The list can be cached on the website for a few minutes.

### Step 2: Load an event and build its form

Load the event whenever the form is rendered, without caching, so the questions and their choices
are current (choices are submitted by their text, see [answers](#questions-and-answers)). Load it in
the language the form is shown in, and submit the registration with the same `locale`.

```curl
curl 'https://hitobito.example.com/api/events/95?include=questions&extra_fields[events]=privacy_policies&locale=de' \
  -H 'X-Token: <service token>' \
  -H 'Accept: application/vnd.api+json' \
  -H 'Content-Type: application/vnd.api+json'
```

Response (shortened)

```json
{
  "data": {
    "id": "95",
    "type": "events",
    "attributes": {
      "name": "Digitalisierung im Parlament",
      "contact_attrs": [
        "first_name", "last_name", "nickname", "company_name", "email",
        "street", "housenumber", "zip_code", "town", "country",
        "birthday", "phone_numbers", "language", "department", "position"
      ],
      "required_contact_attrs": ["email", "first_name", "last_name"],
      "external_application_possible": true,
      "places_available": true,
      "waiting_list_available": false,
      "privacy_policies": [
        {
          "group_id": 9,
          "group_name": "Region Zürich",
          "title": "Datenschutzerklärung Region Zürich",
          "url": "https://hitobito.example.com/rails/active_storage/blobs/proxy/eyJfcmFpbHMi…/datenschutz.pdf"
        }
      ]
    },
    "relationships": {
      "questions": { "data": [{ "type": "event_questions", "id": "173" }] }
    }
  },
  "included": [
    {
      "id": "173",
      "type": "event_questions",
      "attributes": {
        "event_id": 95,
        "question": "Welches Menü?",
        "choices": ["Vegetarisch", "Mit Fleisch"],
        "multiple_choices": false,
        "required": true,
        "position": 1
      }
    }
  ]
}
```

#### Person fields

| Information | Source | Where |
|---|---|---|
| Which fields to show, in which order | **[API]** | `contact_attrs` |
| Which fields are required | **[API]** | `required_contact_attrs` (always contains `first_name`, `last_name` and `email`) |
| Field labels | **[Integrator]** | Not in the API, in no language. Label the core fields below in each of the website's languages. Instance-specific fields (e.g. `department`, `position`) are named by the organisation using hitobito |
| Input types and allowed values | **[Integrator]** | Not in the API, see the table below |

Only show fields listed in `contact_attrs`. Values of other known fields are ignored, unknown
attribute names are rejected with `400`.

| Key | Input | Allowed values |
|---|---|---|
| `first_name`, `last_name`, `nickname` | text | |
| `company_name` | text | Only offered if the instance has company addresses enabled |
| `email` | email | A valid email address. Existing people are recognised by it |
| `address_care_of`, `address_addition`, `street`, `housenumber`, `postbox`, `town` | text | |
| `zip_code` | text | A postcode valid for `country` (if empty, the instance's main country, usually `CH`) |
| `country` | select | ISO 3166-1 alpha-2 code, e.g. `CH`, `DE` |
| `gender` | select | `m`, `w` or empty |
| `birthday` | date | `YYYY-MM-DD` |
| `language` | select | A language code configured on the instance, e.g. `de`, `fr`, `it`, `en`. Confirmation emails are sent in this language. If missing, the `locale` of the request is used |
| `phone_numbers` | phone | One or more numbers, sent as `[{"number": "079 123 45 67"}, {"number": "031 123 45 67", "category_key": "landline"}]`. `category_key` is the key of a phone number category for people. Without it, the number is stored in the instance's mobile category |
| other keys | text | Instance-specific fields, ask the organisation using hitobito |

#### Questions and answers

| Information | Source | Where |
|---|---|---|
| Questions, translated | **[API]** | `included` entries of type `event_questions` |
| Order of the questions | **[API]** | `position`, starting at 1, as in hitobito's own form. Sort by it: the `included` entries are not in this order |
| Field type | **[API]** | `choices` empty: free text. `multiple_choices: false`: one choice (radio buttons). `multiple_choices: true`: any number of choices (checkboxes) |
| Required | **[API]** | `required` |

Only questions meant for registrants are returned; internal questions for organisers are not.

#### Privacy policy

| Information | Source | Where |
|---|---|---|
| Whether consent is needed, title and link of each policy | **[API]** | `privacy_policies` (only with `extra_fields[events]=privacy_policies`). If the list is not empty, show a checkbox with links to all policies and send `privacy_policy_accepted: true`. The URLs are reachable without login |
| Privacy notice of the website itself | **[Integrator]** | The website's own policy on handling the form data before it is sent to hitobito |

#### Availability

| Information | Source | Where |
|---|---|---|
| Show the form at all | **[API]** | `external_application_possible` |
| Hint that the person will be on the waiting list | **[API]** | `places_available: false` and `waiting_list_available: true` |
| Hint that registrations need approval | **[API]** | Only known after submitting, as `registration_status: pending` |

### Step 3: Submit the registration

```curl
curl -X POST 'https://hitobito.example.com/api/events/95/registrations?locale=de' \
  -H 'X-Token: <service token>' \
  -H 'Accept: application/vnd.api+json' \
  -H 'Content-Type: application/vnd.api+json' \
  -d '{
  "data": {
    "type": "event_registrations",
    "attributes": {
      "first_name": "Anna",
      "last_name": "Muster",
      "email": "anna.muster@example.com",
      "company_name": "Muster AG",
      "phone_numbers": [
        {"number": "079 123 45 67"},
        {"number": "031 123 45 67", "category_key": "landline"}
      ],
      "language": "de",
      "privacy_policy_accepted": true,
      "answers": [
        {"question_id": 173, "answer": "Mit Fleisch"},
        {"question_id": 174, "answer": ["Freitag", "Sonntag"]},
        {"question_id": 175, "answer": "Keine Allergien"}
      ]
    }
  }
}'
```

- `answers` contains one entry per answered question. A choice is sent as its text from `choices`,
  in the language of `locale`; for multiple choices, an array of texts. Free text is sent as a
  string. Choices are stored in the language of the person.
- Empty fields can be left out or sent as empty strings.
- `?locale=` sets the language of error messages, and the language of a new person if `language` is
  missing.

What hitobito does:

- It finds an existing person by exactly the same email address (case-insensitive), or creates a new
  person without login and without group membership. Data of existing people is not overwritten,
  except for fields the hitobito instance declares updatable.
- An existing person is only registered if they are a member of a group within the token's
  permission range, or have no active group membership at all (like people created by earlier
  registrations). Members of other groups only are refused.
- It creates the participation with the answers, following the event's rules: participant right away,
  pending approval, or waiting list.
- It sends the participant its usual confirmation email and notifies the event's contact person, as for
  a registration on hitobito itself. The website does not need to send a confirmation of its own.
- If the person is already registered for the event, nothing is changed.

### Step 4: Show the outcome

#### Success: 201 Created

```json
{
  "data": {
    "id": "4b1f0c52-8a2e-4d3b-9f61-0c7e5a3d2b19",
    "type": "event_registrations",
    "attributes": { "registration_status": "participant" }
  },
  "meta": {}
}
```

The response contains no data of the person or participation. The texts for each status are up to the
integrator **[Integrator]**:

| `registration_status` | Meaning | Example text |
|---|---|---|
| `participant` | Registered | "Thank you, you are registered. You will receive a confirmation by email." |
| `pending` | Registration received, awaiting approval by the organisers | "Thank you for your registration. The organisers will get back to you." |
| `waiting_list` | On the waiting list | "The event is full. You are on the waiting list." |

If the person was already registered, the status of that registration is returned, even if the event
is closed or full by now.

#### Validation errors: 422 Unprocessable Entity

All problems are reported at once. Each error points to the submitted attribute in `source.pointer`
and has a code in `meta.code`. `meta.message` is the translated message to show next to the field;
`detail` prefixes it with hitobito's own name of the field, which may differ from the website's label.

```json
{
  "errors": [
    {
      "code": "unprocessable_entity",
      "status": "422",
      "title": "Validation Error",
      "detail": "Nachname muss ausgefüllt werden",
      "source": { "pointer": "/data/attributes/last_name" },
      "meta": { "attribute": "last_name", "message": "muss ausgefüllt werden", "code": "blank" }
    },
    {
      "code": "unprocessable_entity",
      "status": "422",
      "title": "Validation Error",
      "detail": "Für diesen Anlass ist zurzeit keine Anmeldung möglich",
      "source": { "pointer": null },
      "meta": { "attribute": "base", "message": "Für diesen Anlass ist zurzeit keine Anmeldung möglich", "code": "event_not_open" }
    }
  ]
}
```

| Attribute | `meta.code` | Meaning |
|---|---|---|
| person field | `blank` | Required field missing |
| person field | `invalid`, `inclusion`, … | Value not valid, e.g. email, postcode, country |
| `phone_numbers` | `invalid` | Not a valid phone number, or not in the form `[{"number": "…", "category_key": "…"}]` |
| `phone_numbers` | `unknown_category` | No phone number category for people has this `category_key` |
| `phone_numbers` | `category_required` | A number without `category_key`, but the instance has no mobile category |
| `phone_numbers` | `already_assigned` | Two numbers in a category that allows only one per person |
| `email` | `not_registrable` | The email belongs to a person whose group memberships are all outside the token's permission range |
| `privacy_policy_accepted` | `accepted` | Consent missing although the event has privacy policies |
| `answers` | `required` | A required question is not answered |
| `answers` | `invalid_answer` | Not one of the question's `choices` in the language of `locale`, a choice repeated, or wrong type of answer |
| `answers` | `unknown_question` | Question does not belong to the event or is not meant for registrants |
| `answers` | `duplicate_question` | A question is answered twice |
| `base` | `event_not_open` | External registrations disabled, application period over or not yet started |
| `base` | `event_full` | No places and no waiting list |

#### Other errors

| Status | Meaning |
|---|---|
| `400` | Unknown attribute or malformed request |
| `401` | Token missing or invalid |
| `403` | The token may not register for this event: missing scope or write permission, event outside the token's permission range, or the feature toggle is disabled |
| `404` | Event not found |

### Not supported

- Cancelling or changing a registration: people contact the organisers, who handle it in hitobito.
- Confirming the email address before registering: registrations take effect immediately.
