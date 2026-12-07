# Buffers cached-value writes for many records of one table and writes them
# with one `UPDATE ... FROM (VALUES ...)` per set of columns (D13, #5213).
#
# Like `update_columns`: no callbacks, no validations, no timestamps, and the
# in-memory record is updated (without marking attributes dirty) when added,
# so subsequent reads of the record see the new values.
#
#   writer = Shared::Taxonomy::BulkUpdate.new(TaxonName)
#   names.each { |n| writer.add(n, cached: n.get_full_name) }
#   writer.flush
#
# Claude authored the majority of this class (#5213).
#
class Shared::Taxonomy::BulkUpdate

  ROWS_PER_STATEMENT = 1000

  # @return [Hash] {id => {column => value}}
  attr_reader :rows

  def initialize(klass = ::TaxonName)
    @klass = klass
    @rows = {}
  end

  # @param record [ApplicationRecord]
  # @param values [Hash] {column => value}
  def add(record, values)
    return if values.empty?
    raise ActiveRecord::ActiveRecordError, 'cannot update a new record' if record.new_record?

    cast = record.assign_columns_in_memory(values)
    (@rows[record.id] ||= {}).merge!(cast)
    self
  end

  def empty?
    @rows.empty?
  end

  # @return [Integer] the number of rows written
  def flush
    written = 0

    @rows.group_by { |_id, values| values.keys.sort }.each do |columns, group|
      group.each_slice(ROWS_PER_STATEMENT) do |slice|
        @klass.connection.exec_update(update_sql(columns, slice), "#{@klass.name} Bulk Update")
        written += slice.size
      end
    end

    @rows = {}
    written
  end

  private

  def update_sql(columns, slice)
    table = @klass.connection.quote_table_name(@klass.table_name)
    pk = @klass.primary_key

    values = slice.collect do |id, row|
      '(' + ([quoted(pk, id)] + columns.collect { |c| quoted(c, row[c]) }).join(', ') + ')'
    end

    set = columns.collect { |c| "#{quote_column(c)} = v.#{quote_column(c)}" }.join(', ')
    names = ([pk] + columns).collect { |c| quote_column(c) }.join(', ')

    "UPDATE #{table} SET #{set} FROM (VALUES #{values.join(', ')}) AS v(#{names}) " \
      "WHERE #{table}.#{quote_column(pk)} = v.#{quote_column(pk)}"
  end

  def quote_column(name)
    @klass.connection.quote_column_name(name)
  end

  # @return [String] a quoted value with an explicit cast to the column type
  def quoted(column, value)
    serialized = @klass.type_for_attribute(column).serialize(value)
    "#{@klass.connection.quote(serialized)}::#{@klass.columns_hash[column].sql_type}"
  end
end
