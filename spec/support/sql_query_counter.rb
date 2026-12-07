# Counts SQL statements issued while a block runs.
#
# Used to benchmark and assert query budgets, in particular for the
# TaxonName cached-value cascades (#5213).
#
#   result = SqlQueryCounter.count { species.update!(name: 'bus') }
#   result[:total] # => 42
#
module SqlQueryCounter

  IGNORED_NAMES = %w{SCHEMA CACHE}.freeze

  # Statements that are transaction bookkeeping, not data access.
  TRANSACTION_PATTERN = /\A\s*(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE SAVEPOINT|ROLLBACK TO SAVEPOINT)/i

  # @param statements [Array, nil] when provided each counted statement is appended
  # @return [Hash]
  #   :total, :select, :insert, :update, :delete, :other, :seconds
  def self.count(statements: nil, &block)
    tally = Hash.new(0)

    subscriber = lambda do |*, payload|
      next if payload[:cached]
      next if IGNORED_NAMES.include?(payload[:name])

      sql = payload[:sql]
      next if sql =~ TRANSACTION_PATTERN

      kind = case sql
             when /\A\s*(WITH\b.*?\)\s*)?SELECT/im then :select
             when /\A\s*INSERT/i then :insert
             when /\A\s*UPDATE/i then :update
             when /\A\s*DELETE/i then :delete
             else :other
             end

      tally[kind] += 1
      tally[:total] += 1
      statements << sql if statements
    end

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ActiveSupport::Notifications.subscribed(subscriber, 'sql.active_record', &block)
    tally[:seconds] = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(3)

    { total: 0, select: 0, insert: 0, update: 0, delete: 0, other: 0 }.merge(tally)
  end
end
