module Shared::IsData::Annotation
  extend ActiveSupport::Concern

  # See config/initializers/constants/model/annotations.rb for the types, and
  # their order in the radial annotator
  included do
    # @return [Boolean] true if model is an "annotator" (e.g. identifiers, tags,
    #   notes, data attributes, alternate values, citations), i.e. data that
    #   references another data element through a polymorphic association, see
    #   Shared::PolymorphicAnnotator
    def annotates?
      respond_to?(:annotated_object)
    end

    # TODO: consider implications of allowing cloning from any object
    # to any object
    # This should be wrapped in a larger transction
    def clone_annotations(to_object: nil, except: [], only: [])
      return false if to_object.nil?
      a = !only.empty? ? only : (::ANNOTATION_TYPES - except)
      a.each do |t|
        if respond_to?(t)
          send(t).each do |o|
            clone = o.dup
            to_object.send(t) << clone
          end
        end
      end
      to_object
    end
  end

  # TODO: consider implications of allowing cloning from any object
  # to any object
  def move_annotations(to_object: nil, except: [], only: [])
    return false if to_object.nil?

    e = except.map(&:to_sym)
    o = only.map(&:to_sym)

    errors = []

    a = !only.empty? ? o : (::ANNOTATION_TYPES - e)
    a.each do |t|
      if respond_to?(t)
        send(t).each do |i|
          i.annotated_object = to_object

          begin
            i.save!
          rescue ActiveRecord::RecordInvalid => e
            errors.push e
          end

        end
      end
    end
    errors
  end

  module ClassMethods

    def annotates?
      self < Shared::PolymorphicAnnotator ? true : false
    end

    # Determines whether the class can be annotated
    # in one of the following ways
    ::ANNOTATION_TYPES.each do |t|
      define_method("has_#{t}?") do
        k = "Shared::#{t.to_s.singularize.classify.pluralize}".safe_constantize
        self < k ? true : false
      end
    end

    def available_annotation_types
      ::ANNOTATION_TYPES.collect do |a|
        self.send("has_#{a}?") ? a.to_s.classify : nil
      end.compact
    end

  end

  # Determines whether the instance can be annotated
  # in one of the following ways
  ::ANNOTATION_TYPES.each do |t|
    define_method("has_#{t}?") do
      k = "Shared::#{t.to_s.singularize.classify.pluralize}".safe_constantize
      self.class < k ? true : false
    end
  end

  def available_annotation_types
    ::ANNOTATION_TYPES.select do |a|
      self.send("has_#{a}?")
    end
  end

  # Doesn't belong here
  def has_loans?
    self.class < Shared::Loanable ? true : false
  end

  # @return [Hash]
  #   an accessor for the annotations_hash, overwritten by some inheriting classes
  def annotations
    annotations_hash
  end

  # @return [Hash]
  def annotation_metadata(project_id = nil)
    h = {}

    available_annotation_types.each do |t|
      case t

      when :documentation
        if project_id
          h[:documentation] = {total: documentation.where(documentation: {project_id:}).count}
        else
          h[:documentation] = {total: ( send(:documentation).count) }
        end
      when :data_attributes
        # Project scoped, including on community data, see Queries::DataAttribute::Filter
        if project_id
          h[:data_attributes] = {total: data_attributes.where(project_id:).count}
        else
          h[:data_attributes] = {total: data_attributes.count}
        end
      when :attribution
        h[:attribution] = {total: (send(:attribution).present? ? 1 : 0)}
      when :identifiers
        if project_id
          h[:identifiers] = {total: ( send(:identifiers).visible(project_id).count)}
        else
          h[:identifiers] = {total: ( send(:identifiers).count) }
        end
      else
        h[t] = { total: send(t).count }
      end
    end

    h.each { |t, v| v[:scope] = annotation_scope(t) }

    # For display consistency
    h.sort_by { |key, _value| ANNOTATION_TYPES.index(key) }.to_h
  end

  # @return [String]
  #   'community' when annotations of this type are shared across projects,
  #   'mixed' when only some subtypes are (e.g. Identifier::Global), 'project' otherwise
  def annotation_scope(annotation_type)
    return 'project' unless ::Shared::DualAnnotator::ALWAYS_COMMUNITY.include?(self.class.base_class.name)

    case annotation_type.to_sym
    when :alternate_values
      'community'
    when :identifiers
      'mixed'
    else
      'project'
    end
  end

protected

# @return [Hash]
# Contains all "annotations" for this instance
# Keys are those in ANNOTATION_TYPES
# !! Not limited by project: on community data this includes other projects' annotations
def annotations_hash
  result = {}

  result[:citations] = citations if has_citations? && citations.load.any? # Use load since we nearly always are going to reference the result
  result[:data_attributes] = data_attributes if has_data_attributes? && data_attributes.load.any?
  result[:identifiers] = identifiers if has_identifiers? && identifiers.load.any?
  result[:notes] = notes if has_notes? && notes.load.any?
  result[:tags] = tags if has_tags? && tags.load.any?
  result[:depictions] = depictions.order('depictions.position') if has_depictions? && depictions.load.any?
  result[:conveyances] = conveyances.order('conveyances.position') if has_conveyances? && conveyances.load.any?
  result[:confidences] = confidences if has_confidences? && confidences.load.any?
  result[:protocol_relationships] = protocols if has_protocol_relationships? && protocolled?
  result[:alternate_values] = alternate_values if has_alternate_values? && alternate_values.load.any?
  result[:documentation] = documentation if has_documentation? && documentation.load.any?
  result[:attribution] = [attribution] if has_attribution? && attribution.present? # has_one, in an Array like the others
  result[:verifiers] = verifiers if has_verifiers? && verifiers.load.any?

  result
end

end
