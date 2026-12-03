# Helpers and facets for queries that reference Attributions.
#
module Queries::Concerns::Attributions

  extend ActiveSupport::Concern

  def self.params
    [
      :attribution,
      :copyright_after_year,
      :copyright_holder_id,
      :copyright_holder_id_all,
      :copyright_holder_organization_id,
      :copyright_prior_to_year,
      :copyright_year,
      :creator_id,
      :creator_id_all,
      :editor_id,
      :editor_id_all,
      :license,
      :owner_id,
      :owner_id_all,
      :owner_organization_id,

      copyright_holder_id: [],
      copyright_holder_organization_id: [],
      creator_id: [],
      editor_id: [],
      license: [],
      owner_id: [],
      owner_organization_id: [],
    ]
  end

  included do
    # @return [Boolean, nil]
    #   true - has an Attribution
    #   false - has no Attribution
    #   nil - ignored
    attr_accessor :attribution

    # @return [Array]
    # @param creator_id [Array or Person#id]
    #   one or more people id
    attr_accessor :creator_id

    # @return [Boolean]
    # @param creator_id_all [String, nil]
    #   `false`, nil - treat the ids in creator_id as "or"
    #   'true' - treat the ids in creator_id as "and" (only objects with all and only all will match)
    attr_accessor :creator_id_all

    # @return [Array]
    # @param editor_id [Array or Person#id]
    #   one or more people id
    attr_accessor :editor_id

    # @return [Boolean]
    # @param editor_id_all [String, nil]
    #   `false`, nil - treat the ids in editor_id as "or"
    #   'true' - treat the ids in editor_id as "and" (only objects with all and only all will match)
    attr_accessor :editor_id_all

    # @return [Array]
    # @param license [Array or String]
    #    string keys of the CREATIVE_COMMONS_LICENSES list
    attr_accessor :license

    # @return [Array]
    # @param owner_id [Array or Person#id]
    #   one or more people id
    attr_accessor :owner_id

    # @return [Array]
    # @param owner_organization_id [Array or Organization#id]
    #   one or more organization ids
    attr_accessor :owner_organization_id

    # @return [Boolean]
    # @param owner_id_all [String, nil]
    #   `false`, nil - treat the ids in owner_id as "or"
    #   'true' - treat the ids in owner_id as "and" (only objects with all and only all will match)
    attr_accessor :owner_id_all

    # @return [Array]
    # @param copyright_holder_id [Array or Person#id]
    #   one or more people id
    attr_accessor :copyright_holder_id

    # @return [Array]
    # @param copyright_holder_organization_id [Array or Organization#id]
    #   one or more organization ids
    attr_accessor :copyright_holder_organization_id

    # @return [Boolean]
    # @param copyright_holder_id_all [String, nil]
    #   `false`, nil - treat the ids in copyright_holder_id as "or"
    #   'true' - treat the ids in copyright_holder_id as "and" (only objects with all and only all will match)
    attr_accessor :copyright_holder_id_all

    # @return [Number]
    # @param copyright_after_year [Number]
    #   Objects match if their copyright year is > copyright_after_year
    attr_accessor :copyright_after_year

    # @return [Number]
    # @param copyright_prior_to_year [Number]
    #   Objects match if their copyright year is < copyright_prior_to_year
    attr_accessor :copyright_prior_to_year

    # @return [Number]
    # @param copyright_year [Number]
    #   Objects match if their copyright year == copyright_year
    attr_accessor :copyright_year

    def copyright_holder_id
      [@copyright_holder_id].flatten.compact.uniq
    end

    def copyright_holder_organization_id
      [@copyright_holder_organization_id].flatten.compact.uniq
    end

    def creator_id
      [@creator_id].flatten.compact.uniq
    end

    def editor_id
      [@editor_id].flatten.compact.uniq
    end

    def license
      [@license].flatten.compact.uniq.map(&:to_s)
    end

    def owner_id
      [@owner_id].flatten.compact.uniq
    end

    def owner_organization_id
      [@owner_organization_id].flatten.compact.uniq
    end
  end

  def set_attributions_params(params)
    @attribution = boolean_param(params, :attribution)
    @copyright_after_year = params[:copyright_after_year]
    @copyright_holder_id = params[:copyright_holder_id]
    @copyright_holder_id_all = boolean_param(params, :copyright_holder_id_all)
    @copyright_holder_organization_id = params[:copyright_holder_organization_id]
    @copyright_prior_to_year = params[:copyright_prior_to_year]
    @copyright_year = params[:copyright_year]
    @creator_id = params[:creator_id]
    @creator_id_all = boolean_param(params, :creator_id_all)
    @editor_id = params[:editor_id]
    @editor_id_all = boolean_param(params, :editor_id_all)
    @license = params[:license]
    @owner_id = params[:owner_id]
    @owner_id_all = boolean_param(params, :owner_id_all)
    @owner_organization_id = params[:owner_organization_id]
  end

  def self.merge_clauses
    [
      :attribution_facet,
      :copyright_holder_facet,
      :copyright_year_facet,
      :creator_facet,
      :editor_facet,
      :license_facet,
      :owner_facet
    ]
  end

  def attribution_facet
    return nil if attribution.nil?

    if attribution
      referenced_klass.joins(:attribution)
    else
      referenced_klass.where.missing(:attribution)
    end
  end

  def creator_facet
    return nil if creator_id.empty?

    q = referenced_klass
      .joins(attribution: :roles)
      .where(roles: {type: 'AttributionCreator'})
      .where(roles: {person_id: creator_id})

    if creator_id_all
      q
        .group(:id)
        .having("count(#{table.name}.id) = #{creator_id.length}")
    else
      q.distinct
    end
  end

  def editor_facet
    return nil if editor_id.empty?

    q = referenced_klass
      .joins(attribution: :roles)
      .where(roles: {type: 'AttributionEditor'})
      .where(roles: {person_id: editor_id})

    if editor_id_all
      q
        .group(:id)
        .having("count(#{table.name}.id) = #{editor_id.length}")
    else
      q.distinct
    end
  end

  def owner_facet
    return nil if owner_id.empty? && owner_organization_id.empty?

    q = referenced_klass
      .joins(attribution: :roles)
      .where(roles: {type: 'AttributionOwner'})
      .where('roles.person_id IN (?) OR roles.organization_id IN (?)',
        owner_id, owner_organization_id
      )

    if owner_id_all
      q
        .group(:id)
        .having("count(#{table.name}.id) = #{owner_id.length + owner_organization_id.length}")
    else
      q.distinct
    end
  end

  def copyright_holder_facet
    return nil if copyright_holder_id.empty? &&
      copyright_holder_organization_id.empty?

    q = referenced_klass
      .joins(attribution: :roles)
      .where(roles: {type: 'AttributionCopyrightHolder'})
      .where('roles.person_id IN (?) OR roles.organization_id IN (?)',
        copyright_holder_id, copyright_holder_organization_id
      )

    if copyright_holder_id_all
      q
        .group(:id)
        .having("count(#{table.name}.id) = #{copyright_holder_id.length + copyright_holder_organization_id.length}")
    else
      q.distinct
    end
  end

  def license_facet
    return nil if license.empty?

    referenced_klass.joins(:attribution).where(attribution: { license: }).distinct
  end

  def copyright_year_facet
    return nil if copyright_year.nil? && copyright_after_year.nil? &&
      copyright_prior_to_year.nil?

    if copyright_year
      return referenced_klass.joins(:attribution).where(attribution: { copyright_year: })
    end

    t = ::Attribution.arel_table
    if copyright_after_year && copyright_prior_to_year.nil?
      y = t[:copyright_year].gt(copyright_after_year)
    elsif copyright_after_year.nil? && copyright_prior_to_year
      y = t[:copyright_year].lt(copyright_prior_to_year)
    else
      y = t[:copyright_year].gt(copyright_after_year).and(
          t[:copyright_year].lt(copyright_prior_to_year)
        )
    end

    referenced_klass.joins(:attribution).where(y)
  end

end
