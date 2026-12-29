#  Copyright (c) 2025-2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module PassDefinitionsHelper
  COLOR_DOT_STYLE = "display:inline-block;width:1em;height:1em;border-radius:50%;" \
    "border:1px solid black;vertical-align:middle;margin-right:0.4em"
  LOGO_PREVIEW_SIZE = [300, 100].freeze

  def format_pass_definition_name(pass_definition)
    content_tag(:strong) do
      if can?(:show, pass_definition)
        link_to(
          pass_definition.name,
          group_pass_definition_path(pass_definition.owner, pass_definition)
        )
      else
        pass_definition.name
      end
    end
  end

  def format_pass_definition_logo_icon(pass_definition)
    pass_definition_logo_preview(pass_definition.logo_icon)
  end

  def format_pass_definition_logo_banner(pass_definition)
    pass_definition_logo_preview(pass_definition.logo_banner)
  end

  def format_pass_definition_logo_secondary(pass_definition)
    pass_definition_logo_preview(pass_definition.logo_secondary)
  end

  def format_pass_definition_template_key(pass_definition)
    pass_definition_template_label(pass_definition.template_key)
  end

  def format_pass_definition_background_color(pass_definition)
    color = pass_definition.background_color
    safe_join([content_tag(:span, "", style: "#{COLOR_DOT_STYLE};background:#{color}"), color])
  end

  def pass_definition_template_label(key)
    t("activerecord.attributes.pass_definition.template_keys.#{key}", default: key.titleize)
  end

  # Logos as stored in the database, unaffected by pending uploads or removals of the entry.
  def pass_definition_stored_logos(pass_definition)
    return {} if pass_definition.new_record?

    @pass_definition_stored_logos ||= {}
    @pass_definition_stored_logos[pass_definition.id] ||= ActiveStorage::Attachment
      .where(record: pass_definition).includes(:blob).index_by(&:name)
  end

  def pass_definition_stored_logo_preview(pass_definition, attr, **options)
    stored_logo = pass_definition_stored_logos(pass_definition)[attr.to_s]
    pass_definition_logo_preview(stored_logo, **options)
  end

  def pass_definition_logo_preview(attachment, **options)
    return if attachment.blank?

    image_tag(attachment.variant(resize_to_limit: LOGO_PREVIEW_SIZE),
      style: "max-height: 3em", **options)
  end
end
