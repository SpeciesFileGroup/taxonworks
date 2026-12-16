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
  #   of `klass`, possibly with duplicates or grouped, so use it as a
  #   subquery, e.g. `where(id: people_in_role(...).select(:id))`
  def people_in_role(klass, roles_association, person_ids, all: false)
    person_ids = person_ids.uniq
    q = klass.joins(roles_association).where(roles: { person_id: person_ids })

    return q unless all

    q.group(klass.arel_table[:id])
      .having(role_table[:person_id].count(true).eq(person_ids.length))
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
