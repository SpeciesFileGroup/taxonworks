# Helpers for queries that reference Roles 
module Queries::Concerns::Roles

  extend ActiveSupport::Concern

  included do
  end

  # def set_roles_params(params)
  #   @people_ids = params[:people_ids].blank? ? [] : params[:people_ids]
  # end

  # @return [Arel::Table]
  def role_table 
    ::Role.arel_table
  end

  # @return [Arel::Table]
  def person_table 
    ::Person.arel_table
  end

  # @param klass [Class] a role object class, e.g. `::CollectingEvent`
  # @param roles_association [Symbol] the `klass` association to roles of one
  #   type, e.g. `:collector_roles`
  # @param person_ids [Array]
  # @param all [Boolean]
  #   `false` - match `klass` records with a role for any of `person_ids`
  #   `true` - match `klass` records with a role for every one of `person_ids`
  # @return [ActiveRecord::Relation]
  #   of Role, selecting the distinct ids of the matching `klass` records
  #   as `role_object_id`; read from roles alone, `klass` isn't joined
  def role_object_ids_of_people(klass, roles_association, person_ids, all: false)
    person_ids = person_ids.uniq
    reflection = klass.reflect_on_association(roles_association)

    q = reflection.klass.where(
      reflection.type => klass.base_class.name,
      person_id: person_ids
    ).select(:role_object_id)

    return q.distinct unless all

    q.group(:role_object_id)
      .having(role_table[:person_id].count(true).eq(person_ids.length))
  end

  # `target` records with a `roles_association` role on `klass` for
  # `person_ids`, joined to a subquery that starts from roles. Prefer this to
  # `where(id: <klass joined to roles>)`: filter pages are an unordered LIMIT,
  # and for that the planner walks `target` in id order, probing each row,
  # until it finds enough matches. When a person's records sit late in id
  # order that's most of the table (seconds); this reads only their roles (ms).
  # @param target [Class] e.g. `::CollectingEvent`
  # @param target_key [Symbol] the `klass` column holding `target` ids,
  #   e.g. `:collecting_event_id` when `klass` is `::Georeference`
  # @param klass, roles_association, person_ids, all see `role_object_ids_of_people`
  # @return [ActiveRecord::Relation]
  #   of `target`, without duplicates
  def target_with_people_in_role(target, klass, roles_association, person_ids, target_key: :id, all: false)
    ids = role_object_ids_of_people(klass, roles_association, person_ids, all:)
    key = :role_object_id

    if target_key != :id
      r = "#{roles_association}_objects_"
      ids = klass
        .joins("INNER JOIN (#{ids.to_sql}) AS #{r} ON #{r}.role_object_id = #{klass.table_name}.id")
        .select(klass.arel_table[target_key]).distinct
      key = target_key
    end

    a = "#{roles_association}_people_"

    target.joins(
      "INNER JOIN (#{ids.to_sql}) AS #{a} ON #{a}.#{key} = #{target.table_name}.id"
    )
  end

  def matching_person_cached(role = nil)
    return nil if no_terms? || !role
    k = table.name.classify.safe_constantize

    k.where(
      ::Role.joins(:person)
      .where(
        role_table[:role_object_id].eq(table[:id])
      .and(role_table[:role_object_type].eq(table.name.classify))
      .and(person_table[:cached].matches(start_and_end_wildcard))
      .and(role_table[:type].eq(role.capitalize))
    ).arel.exists
    )
  end

end
