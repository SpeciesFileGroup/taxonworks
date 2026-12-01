module BatchLoad

  # The citations of one citable object (e.g. an asserted distribution) while
  # a batch file is processed: those already in the database, and those
  # given by accepted lines of the file.
  #
  # Answers "who already cites this source?" and "who already gives the
  # original citation?" with a line number, or `DATABASE`, so the file and
  # the database are one question.
  #
  # Doesn't build anything itself.
  class CitedObject

    DATABASE = :database

    # @return [ActiveRecord::Base, nil]
    #   the cited object, in the database or built by an earlier line;
    #   nil until a line builds it
    attr_accessor :object

    # @param object [ActiveRecord::Base, nil]
    #   the existing object, if there is one
    def initialize(object)
      @object = object
      @citing_source = {}
      @original_by = nil

      return unless object&.persisted?

      object.citations.pluck(:source_id, :is_original).each do |source_id, is_original|
        @citing_source[source_id] = DATABASE
        @original_by = DATABASE if is_original
      end
    end

    # Any citation of the source counts, with or without pages. That's
    # stricter than Citation's uniqueness validation (scoped to pages), since
    # a page-less citation next to a paged one of the same source is probably
    # not useful.
    # @return [Integer, DATABASE, nil]
    #   the line, or the database, already citing the source
    def cited_by(source)
      @citing_source[source.id]
    end

    # @return [Integer, DATABASE, nil]
    #   the line, or the database, already giving the original citation
    def original_by
      @original_by
    end

    # Record that `line` cites `source`.
    def cite(line, source, is_original:)
      @citing_source[source.id] = line
      @original_by = line if is_original
    end
  end
end
