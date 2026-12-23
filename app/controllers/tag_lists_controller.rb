class TagListsController < ListController
  include FilteredPeople

  self.nesting = Group

  skip_authorization_check
  skip_authorize_resource

  helper_method :group, :people_ids

  MISSING_IDS_LIMIT = 50

  respond_to :js, only: [:new, :deletable, :new_import]

  before_action :authorize_import, only: [:new_import, :import]

  def create
    return reject_unknown_tags(list_filter_params) unless tags_permitted?(people_ids)

    Bulk::TagAddJob.new(people_ids, tag_names).enqueue!
    redirect_to_people
  end

  def destroy
    Bulk::TagRemoveJob.new(people_ids, tag_names).enqueue!
    redirect_to_people
  end

  def new
    @people_count = people.count
  end

  def new_import
    @tag_query_person = importable_people.first
  end

  def import
    return reject_unknown_tags unless tags_permitted?(found_ids)

    tagged_ids = tag_names.present? ? found_ids : []
    Bulk::TagAddJob.new(tagged_ids, tag_names).enqueue! if tagged_ids.present?

    redirect_to(group_people_path(group),
      notice: flash_message(:success, count: tagged_ids.size),
      alert: missing_ids_message(import_ids - found_ids))
  end

  def deletable
    counts = ActsAsTaggableOn::Tagging
      .where(taggable_type: Person.name, taggable_id: people.reselect(:id))
      .group(:tag_id)
      .distinct
      .count(:taggable_id)
    tags = ActsAsTaggableOn::Tag.where(id: counts.keys).order(:name).index_by(&:id)
    @existing_tags = tags.each_with_object({}) do |(id, tag), hash|
      hash[tag] = counts[tag.id]
    end
  end

  private

  def redirect_to_people
    redirect_to(group_people_path(group, list_filter_params),
      notice: flash_message(:success, count: people.count))
  end

  def flash_message(type, attrs = {})
    I18n.t("#{controller_name}.#{action_name}.#{type}", **attrs)
  end

  def tags_permitted?(ids)
    return true if ids.empty? || unknown_tags.empty?

    Person.where(id: ids).preload_groups.any? { |person| can?(:create_tags, person) }
  end

  def unknown_tags
    @unknown_tags ||= ActsAsTaggableOn::Tag.unknown_names(tag_names)
  end

  def reject_unknown_tags(redirect_params = {})
    redirect_to(group_people_path(group, redirect_params),
      alert: I18n.t("tag_lists.unknown_tags", tags: unknown_tags.join(", ")))
  end

  def authorize_import
    authorize!(:import_person_tags, group)
  end

  def importable_people
    Person
      .where(id: Person.in_or_below(group).select(:id))
      .merge(Person.accessible_by(PersonWritables.new(current_user)))
  end

  def found_ids
    @found_ids ||= importable_people.where(id: import_ids).pluck(:id)
  end

  def import_ids
    @import_ids ||= params[:import_ids].to_s.split(/[\s,;]+/).grep(/\A\d+\z/).map(&:to_i).uniq
  end

  def missing_ids_message(ids)
    return if ids.empty?

    flash_message(:missing,
      ids: ids.sort.first(MISSING_IDS_LIMIT).join(", "),
      count: [ids.size - MISSING_IDS_LIMIT, 0].max)
  end

  def group
    @group ||= Group.find(params[:group_id])
  end

  def people_ids
    @people_ids ||= people.pluck(:id)
  end

  def people
    @people ||= all_filtered_or_listed_people.unscope(:order)
  end

  def tags
    @tags ||= ActsAsTaggableOn::Tag.find_or_create_all_with_like_by_name(tag_names)
  end

  def tag_names
    if params[:tags].is_a?(Array)
      params[:tags].each(&:strip)
    else
      list_param(:tags)
    end
  end

  def accessibles_class = PersonWritables
end
