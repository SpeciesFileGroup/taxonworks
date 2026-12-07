# A directed, typed edge store with a level-synchronous breadth-first traversal.
#
# Rails-agnostic. Nodes are any hashable value (typically Integer ids).
#
# Breadth-first by level is used because each level (frontier) can be expanded
# in a single batch, e.g. one database query per level rather than per node.
# The visited set guarantees termination on cyclic networks.
#
#   network = Utilities::Network.new
#   t = network.traverse([seed_id]) do |frontier|
#     # return an Enumerable of [from, to, kind] for nodes in frontier
#   end
#   t.visited # => Set of reached nodes
#
# Claude authored the majority of this class (#5213).
#
class Utilities::Network

  # The result of a traversal
  class Traversal
    # @return [Set]
    attr_reader :visited

    # @return [Array of Arrays]
    #   nodes first reached at each level, level 0 are the seeds
    attr_reader :levels

    def initialize(visited, levels, truncated)
      @visited = visited
      @levels = levels
      @truncated = truncated
    end

    # @return [Boolean]
    #   true if a max_nodes or max_depth limit stopped the traversal
    #   before a fixed point was reached
    def truncated?
      @truncated
    end

    # @return [Integer]
    def size
      visited.size
    end

    # @return [Integer]
    #   the number of levels beyond the seeds
    def depth
      [levels.size - 1, 0].max
    end
  end

  def initialize
    # { from => { to => Set[kind, ...] } }
    @adjacency = Hash.new { |h, k| h[k] = {} }
  end

  # @return [self]
  def add_edge(from, to, kind = nil)
    (@adjacency[from][to] ||= Set.new) << kind
    @adjacency[to] unless @adjacency.key?(to) # register the node
    self
  end

  # @param edges [Enumerable] of [from, to, kind]
  def add_edges(edges)
    edges.each { |from, to, kind| add_edge(from, to, kind) }
    self
  end

  # @return [Array]
  def nodes
    @adjacency.keys
  end

  # @return [Integer]
  def edge_count
    @adjacency.values.sum { |targets| targets.values.sum(&:size) }
  end

  # @param kinds [Array, nil] restrict to edges of these kinds
  # @return [Array]
  def neighbors(node, kinds: nil)
    return [] unless @adjacency.key?(node)
    @adjacency[node].each_with_object([]) do |(to, edge_kinds), a|
      a << to if kinds.nil? || edge_kinds.intersect?(kinds.to_set)
    end
  end

  # Traverse to a fixed point (no new nodes) from seeds.
  #
  # @param seeds [Array]
  # @param max_nodes [Integer, nil] stop once this many nodes are visited
  # @param max_depth [Integer, nil] stop after this many levels beyond the seeds
  # @param kinds [Array, nil] only follow edges of these kinds
  # @yield [frontier] optional, called once per level with the nodes not yet
  #   expanded, must return an Enumerable of [from, to, kind] which are added
  #   to the network before neighbors are read
  # @return [Traversal]
  def traverse(seeds, max_nodes: nil, max_depth: nil, kinds: nil, &expander)
    visited = Set.new
    levels = []
    truncated = false

    frontier = []
    seeds.each do |s|
      next if visited.include?(s)
      if max_nodes && visited.size >= max_nodes
        truncated = true
        break
      end
      visited << s
      frontier << s
    end
    levels << frontier unless frontier.empty?

    until frontier.empty? || truncated
      if max_depth && levels.size > max_depth
        truncated = frontier.any? { |n| unvisited_neighbors?(n, visited, kinds, expander) }
        break
      end

      add_edges(expander.call(frontier)) if expander

      next_frontier = []
      frontier.each do |n|
        neighbors(n, kinds:).each do |m|
          next if visited.include?(m)
          if max_nodes && visited.size >= max_nodes
            truncated = true
            break
          end
          visited << m
          next_frontier << m
        end
        break if truncated
      end

      levels << next_frontier unless next_frontier.empty?
      frontier = next_frontier
    end

    Traversal.new(visited, levels, truncated)
  end

  private

  # Only consulted for max_depth reporting. When an expander is used the
  # frontier has not been expanded, so we conservatively report truncation.
  def unvisited_neighbors?(node, visited, kinds, expander)
    return true if expander
    neighbors(node, kinds:).any? { |m| !visited.include?(m) }
  end
end
