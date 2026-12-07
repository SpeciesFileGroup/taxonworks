require 'rails_helper'

describe Utilities::Network do

  let(:network) { Utilities::Network.new }

  context 'edges' do
    before do
      network.add_edge(1, 2, :child)
      network.add_edge(1, 3, :synonym)
      network.add_edge(2, 4, :child)
    end

    specify '#nodes' do
      expect(network.nodes).to contain_exactly(1, 2, 3, 4)
    end

    specify '#neighbors' do
      expect(network.neighbors(1)).to contain_exactly(2, 3)
    end

    specify '#neighbors filtered by kind' do
      expect(network.neighbors(1, kinds: [:synonym])).to contain_exactly(3)
    end

    specify 'duplicate edges are stored once' do
      network.add_edge(1, 2, :child)
      expect(network.edge_count).to eq(3)
    end
  end

  context '#traverse over stored edges' do
    before do
      network.add_edge(1, 2)
      network.add_edge(2, 3)
      network.add_edge(3, 1) # cycle
      network.add_edge(3, 4)
      network.add_edge(9, 10) # disconnected
    end

    let(:t) { network.traverse([1]) }

    specify 'visits all reachable nodes, including seeds' do
      expect(t.visited).to contain_exactly(1, 2, 3, 4)
    end

    specify 'terminates on cycles' do
      expect(t.levels).to eq([[1], [2], [3], [4]])
    end

    specify '#size' do
      expect(t.size).to eq(4)
    end

    specify '#depth' do
      expect(t.depth).to eq(3)
    end

    specify 'is not truncated' do
      expect(t.truncated?).to be false
    end

    specify 'max_nodes truncates' do
      r = network.traverse([1], max_nodes: 2)
      expect(r.truncated?).to be true
      expect(r.size).to eq(2)
    end

    specify 'max_depth limits levels' do
      r = network.traverse([1], max_depth: 1)
      expect(r.visited).to contain_exactly(1, 2)
      expect(r.truncated?).to be true
    end

    specify 'kinds filter edges' do
      network.add_edge(1, 20, :other)
      expect(network.traverse([1], kinds: [nil]).visited).not_to include(20)
    end
  end

  context '#traverse with a lazy expander' do
    # Simulates loading edges per frontier, e.g. one query per level.
    let(:graph) { {1 => [2, 3], 2 => [4], 3 => [4, 1], 4 => []} }

    specify 'calls the expander once per level with only unvisited nodes' do
      calls = []
      t = network.traverse([1]) do |frontier|
        calls << frontier.sort
        frontier.flat_map { |n| graph[n].collect { |m| [n, m, :edge] } }
      end

      expect(calls).to eq([[1], [2, 3], [4]])
      expect(t.visited).to contain_exactly(1, 2, 3, 4)
    end

    specify 'expanded edges are retained in the network' do
      network.traverse([1]) do |frontier|
        frontier.flat_map { |n| graph[n].collect { |m| [n, m, :edge] } }
      end
      expect(network.neighbors(3)).to contain_exactly(4, 1)
    end
  end

  specify 'multiple seeds' do
    network.add_edge(1, 2)
    network.add_edge(5, 6)
    expect(network.traverse([1, 5]).visited).to contain_exactly(1, 2, 5, 6)
  end
end
