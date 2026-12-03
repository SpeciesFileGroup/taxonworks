module BiologicalAssociationsHelper
  include RecordNavigationHelper

  def biological_association_tag(biological_association)
    return nil if biological_association.nil?

    object_tag(biological_association.biological_association_subject) + ' ' + content_tag(:span, biological_relationship_tag(biological_association.biological_relationship), class: :notice) + ' ' +
      object_tag(biological_association.biological_association_object)
  end

  def label_for_biological_association(biological_association)
    return nil if biological_association.nil?

    label_for(biological_association.biological_association_subject) +
    ' ' +
    label_for_biological_relationship(
      biological_association.biological_relationship
    ) +
    ' ' +
    label_for(biological_association.biological_association_object)
  end

  def biological_association_autocomplete_tag(biological_association, term = nil)
    return nil if biological_association.nil?

    mark_tag(biological_association_tag(biological_association), term)
  end

  def biological_associations_search_form
    render('/biological_associations/quick_search_form')
  end

  def biological_association_link(biological_association)
    return nil if biological_association.nil?

    link_to(object_tag(biological_association.biological_association_subject).html_safe, biological_association.biological_association_subject.metamorphosize) + ' ' +
      link_to(content_tag(:span, biological_relationship_tag(biological_association.biological_relationship), class: :notice).html_safe, biological_association) + ' ' +
      link_to(object_tag(biological_association.biological_association_object).html_safe, biological_association.biological_association_object.metamorphosize)
    #link_to(biological_association_tag(biological_association).html_safe, biological_association)
  end

  def family_by_genus_summary(scope)
    r = { }

    scope.find_each do |o|
      i = o.biological_association_subject.taxonomy

      j = o.biological_association_object.taxonomy

      gk = i['kingdom'] || 'unknown'
      g = i['genus']&.compact&.join(' ') || 'unknown'

      fk = j['kingdom'] || 'unknown'
      f = j['family'] || 'unknown'

      r[gk] ||= {}
      r[gk][g] ||= {}
      r[gk][g][fk] ||= {}
      r[gk][g][fk][f] ||= 0
      r[gk][g][fk][f] += 1
    end

    r
  end

  def simple_hash(biological_associations)
    h = []

    biological_associations.each do |b|
      types = biological_relationship_types(b.biological_relationship)

      r = %I{order family genus}.inject({}) { |hsh, r| hsh[('subject_' + r.to_s).to_sym] = [b.biological_association_subject.taxonomy[r.to_s]].flatten.compact.join(' '); hsh }
       r.merge!(
        # types: biological_relationship_types(b.biological_relationship),
        subject: label_for(b.biological_association_subject),
        subject_properties: types[:subject].join('|').presence,
        biological_relationships: label_for(b.biological_relationship),
        object_properties: types[:object].join('|').presence,
        object: label_for(b.biological_association_object),
      )

       r.merge! %I{order family genus}.inject({}) { |hsh, r| hsh[('object_' + r.to_s).to_sym] = [b.biological_association_object.taxonomy[r.to_s]].flatten.compact.join(' '); hsh }
     h.push r
    end

    h
  end

  # Built from BiologicalAssociationIndex; a missing or stale index is a bug
  # in index maintenance, not something to work around here.
  def extended_hash(biological_associations)
    biological_associations = biological_associations.to_a
    ActiveRecord::Associations::Preloader.new(
      records: biological_associations,
      associations: { biological_association_index: [:subject_otu, :object_otu] }
    ).call

    biological_associations.map do |b|
      i = b.biological_association_index

      {
        subject_order: i&.subject_order.to_s,
        subject_family: i&.subject_family.to_s,
        subject_genus: i&.subject_genus.to_s,
        id: b.id,
        subject_id: b.biological_association_subject_id,
        subject_otu_id: i&.subject_otu_id,
        subject_taxon_name_id: i&.subject_otu&.taxon_name_id,
        subject_type: b.biological_association_subject_type,
        subject: i&.subject_label,
        subject_properties: extended_hash_properties(i&.subject_properties),
        biological_relationship_id: b.biological_relationship_id,
        biological_relationships: i&.relationship_name,
        object_properties: extended_hash_properties(i&.object_properties),
        object_id: b.biological_association_object_id,
        object_otu_id: i&.object_otu_id,
        object_taxon_name_id: i&.object_otu&.taxon_name_id,
        object_type: b.biological_association_object_type,
        object: i&.object_label,
        object_order: i&.object_order.to_s,
        object_family: i&.object_family.to_s,
        object_genus: i&.object_genus.to_s
      }
    end
  end

  # The index joins properties with Export::Dwca::DELIMITER; this endpoint has
  # always used '|'.
  def extended_hash_properties(index_properties)
    index_properties&.split(Export::Dwca::DELIMITER)&.join('|')
  end

end
