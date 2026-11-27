# frozen_string_literal: true

# Unit tests for the pure-Ruby CPM engine. They do NOT need OpenProject or Rails:
#
#   ruby test/cpm_test.rb
#
require "minitest/autorun"
require_relative "../app/services/critical_path/cpm"

class CpmTest < Minitest::Test
  def run_cpm(nodes, relations = [])
    CriticalPath::Cpm.new(nodes:, relations:).call
  end

  def node(duration, parent_id = nil) = { duration:, parent_id: }

  def test_empty_project
    result = run_cpm({})
    assert result.success?
    assert_equal 0, result.payload[:project_duration]
    assert_empty result.payload[:critical_ids]
  end

  # A(3) -> B(2) -> D(4)   = 9 days, critical
  # A(3) -> C(1) -> D(4)   C has 1 day of float
  def test_classic_diamond
    nodes = { a: node(3), b: node(2), c: node(1), d: node(4) }
    relations = [[:a, :b, 0], [:a, :c, 0], [:b, :d, 0], [:c, :d, 0]]
    result = run_cpm(nodes, relations)

    assert result.success?
    assert_equal 9, result.payload[:project_duration]
    assert_equal %i[a b d].sort, result.payload[:critical_ids].sort
    assert_equal 1, result.payload[:tasks][:c][:total_float]
  end

  def test_lag_moves_the_critical_path
    # Without lag A->B->D is critical; 3 days of lag on C->D makes A->C->D longer.
    nodes = { a: node(3), b: node(2), c: node(1), d: node(4) }
    relations = [[:a, :b, 0], [:a, :c, 0], [:b, :d, 0], [:c, :d, 3]]
    result = run_cpm(nodes, relations)

    assert_equal 11, result.payload[:project_duration]
    assert_equal %i[a c d].sort, result.payload[:critical_ids].sort
    assert_equal 2, result.payload[:tasks][:b][:total_float]
  end

  def test_independent_tasks_only_longest_is_critical
    result = run_cpm({ a: node(5), b: node(2) })
    assert_equal [:a], result.payload[:critical_ids]
    assert_equal 3, result.payload[:tasks][:b][:total_float]
  end

  def test_milestone_on_the_path_is_critical
    nodes = { a: node(4), m: node(0), b: node(2) }
    result = run_cpm(nodes, [[:a, :m, 0], [:m, :b, 0]])
    assert_equal %i[a m b].sort, result.payload[:critical_ids].sort
  end

  def test_cycle_is_reported
    result = run_cpm({ a: node(1), b: node(1) }, [[:a, :b, 0], [:b, :a, 0]])
    refute result.success?
    assert_equal :cycle, result.error_key
  end

  def test_unscheduled_task_is_never_critical
    result = run_cpm({ a: node(3), u: node(nil) }, [[:u, :a, 0]])
    assert_equal [:a], result.payload[:critical_ids]
    assert_equal [:u], result.payload[:unscheduled_ids]
  end

  # Lot L contains X(2) and Y(5). Z follows the whole lot.
  # The relation is expanded to X->Z and Y->Z ; Y->Z is critical, L is a critical parent.
  def test_relation_on_summary_is_expanded_to_leaves
    nodes = { l: node(nil), x: node(2, :l), y: node(5, :l), z: node(1) }
    result = run_cpm(nodes, [[:l, :z, 0]])

    assert_equal 6, result.payload[:project_duration]
    assert_equal %i[y z].sort, result.payload[:critical_ids].sort
    assert_equal [:l], result.payload[:critical_parent_ids]
    refute_includes result.payload[:critical_ids], :l # summaries are never "critical" themselves
  end

  def test_duplicate_relations_keep_the_largest_lag
    result = run_cpm({ a: node(1), b: node(1) }, [[:a, :b, 1], [:a, :b, 4]])
    assert_equal 6, result.payload[:project_duration]
  end

  def test_relations_to_unknown_nodes_are_ignored
    result = run_cpm({ a: node(2) }, [[:a, :hidden, 0], [:hidden, :a, 0]])
    assert result.success?
    assert_equal [:a], result.payload[:critical_ids]
  end

  def test_expanded_edges_limit
    nodes = { p: node(nil), q: node(nil) }
    10.times { |i| nodes[:"p#{i}"] = node(1, :p) }
    10.times { |i| nodes[:"q#{i}"] = node(1, :q) }
    result = CriticalPath::Cpm.new(nodes:, relations: [[:p, :q, 0]], max_expanded_edges: 50).call
    refute result.success?
    assert_equal :too_many_relations, result.error_key
  end
end
