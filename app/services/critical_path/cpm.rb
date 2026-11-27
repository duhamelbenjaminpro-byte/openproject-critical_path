# frozen_string_literal: true

#-- copyright
# openproject-critical_path — Critical Path Method for OpenProject
# Copyright (C) 2026 the openproject-critical_path contributors
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 3.
# See the LICENSE file for details.
#++

require "set"

module CriticalPath
  # Pure-Ruby Critical Path Method (CPM) engine.
  #
  # This class has NO dependency on Rails or OpenProject: it only works on plain
  # Ruby hashes and arrays. This makes it easy to unit test (see test/cpm_test.rb)
  # and to reuse in another tool.
  #
  # == Input
  #
  #   nodes     = { id => { duration: Integer | nil, parent_id: id | nil } }
  #   relations = [[predecessor_id, successor_id, lag], ...]
  #
  # * +duration+ is expressed in an abstract time unit (OpenProject: working days).
  #   +nil+ means "unscheduled": the node is computed with a duration of 0 and is
  #   never reported as critical.
  # * +lag+ is the minimum gap between the end of the predecessor and the start
  #   of the successor (same unit). Negative values ("leads") are accepted.
  # * Relations are Finish-to-Start, which is the only dependency type OpenProject
  #   supports ("follows" / "precedes").
  #
  # == Hierarchy (summary tasks)
  #
  # A node that has children is a *summary* (OpenProject: parent work package).
  # Summaries are excluded from the network: their own dates are derived from
  # their children. A relation that points to a summary is expanded to all of its
  # leaf descendants, e.g. "B follows Lot A" means "B follows every leaf of Lot A".
  # A summary is reported as critical-parent when at least one leaf below it is
  # critical.
  #
  # == Algorithm
  #
  # 1. Topological sort (Kahn) — detects cycles.
  # 2. Forward pass:  ES(j) = max(EF(i) + lag(i,j)),  EF = ES + duration
  # 3. Backward pass: LF(i) = min(LS(j) - lag(i,j)),  LS = LF - duration
  # 4. Total float = LS - ES ; critical  <=>  total float == 0
  #
  # Complexity: O(N + E) after the summary expansion.
  class Cpm
    Result = Struct.new(:success, :payload, :error_key, :error_args, keyword_init: true) do
      def success? = success
    end

    # @param nodes [Hash{Object => Hash}] see class documentation
    # @param relations [Array<Array(Object, Object, Integer)>] [pred, succ, lag]
    # @param max_expanded_edges [Integer] safety limit after summary expansion
    def initialize(nodes:, relations:, max_expanded_edges: 100_000)
      @nodes = nodes
      @relations = relations
      @max_expanded_edges = max_expanded_edges
    end

    # @return [Result] payload keys: :project_duration, :critical_ids,
    #   :critical_parent_ids, :unscheduled_ids, :tasks ({ id => {es, ef, ls, lf, total_float} })
    def call
      return success(empty_payload) if @nodes.empty?

      build_hierarchy
      edges = build_edges
      return edges if edges.is_a?(Result) # limit exceeded

      compute(edges)
    end

    private

    # ---------------------------------------------------------------- hierarchy

    def build_hierarchy
      @children    = {}
      @durations   = {}
      @unscheduled = Set.new

      @nodes.each do |id, attrs|
        parent_id = attrs[:parent_id]
        # Only keep parent links that stay inside the provided node set
        (@children[parent_id] ||= []) << id if parent_id && @nodes.key?(parent_id)

        duration = attrs[:duration]
        @unscheduled << id if duration.nil?
        @durations[id] = duration.nil? ? 0 : [duration.to_i, 0].max
      end

      @leaves    = @nodes.keys.reject { |id| @children.key?(id) }
      @parents   = @nodes.keys - @leaves
      @leaf_memo = {}
    end

    # All leaf descendants of +id+ (or [id] itself when it is a leaf). Memoized.
    def leaf_descendants(id)
      @leaf_memo[id] ||=
        if (kids = @children[id])
          kids.flat_map { |kid| leaf_descendants(kid) }.uniq
        else
          [id]
        end
    end

    # ------------------------------------------------------------------- edges

    # Expands relations on summaries to their leaves and de-duplicates them.
    # When the same (pred, succ) pair appears several times, the largest lag wins
    # because it is the most constraining one.
    def build_edges
      edges = {}
      @relations.each do |pred_id, succ_id, lag|
        next unless @nodes.key?(pred_id) && @nodes.key?(succ_id)

        leaf_descendants(pred_id).each do |pred|
          leaf_descendants(succ_id).each do |succ|
            next if pred == succ

            key = [pred, succ]
            edges[key] = [edges.fetch(key, -Float::INFINITY), lag.to_i].max
            if edges.size > @max_expanded_edges
              return failure(:too_many_relations, max: @max_expanded_edges)
            end
          end
        end
      end
      edges
    end

    # ----------------------------------------------------------------- compute

    def compute(edges)
      successors = Hash.new { |hash, key| hash[key] = [] }
      indegree   = @leaves.to_h { |id| [id, 0] }

      edges.each do |(pred, succ), lag|
        successors[pred] << [succ, lag]
        indegree[succ] += 1
      end

      order = topological_order(successors, indegree)
      return failure(:cycle) if order.size < @leaves.size

      es, ef, project_duration = forward_pass(order, successors)
      ls, lf = backward_pass(order, successors, project_duration)

      build_payload(order, es, ef, ls, lf, project_duration)
    end

    # Kahn's algorithm. Nodes left out of the returned order belong to a cycle.
    def topological_order(successors, indegree)
      queue = @leaves.select { |id| indegree[id].zero? }
      order = []
      index = 0
      while index < queue.size
        node = queue[index]
        index += 1
        order << node
        successors[node].each do |succ, _lag|
          indegree[succ] -= 1
          queue << succ if indegree[succ].zero?
        end
      end
      order
    end

    # Earliest start / earliest finish. Start of the project = 0.
    def forward_pass(order, successors)
      es = Hash.new(0)
      ef = {}
      order.each do |node|
        ef[node] = es[node] + @durations[node]
        successors[node].each { |succ, lag| es[succ] = [es[succ], ef[node] + lag].max }
      end
      [es, ef, ef.values.max || 0]
    end

    # Latest finish / latest start, without delaying the project end.
    def backward_pass(order, successors, project_duration)
      lf = {}
      ls = {}
      order.reverse_each do |node|
        lf[node] = if successors[node].empty?
                     project_duration
                   else
                     successors[node].map { |succ, lag| ls[succ] - lag }.min
                   end
        ls[node] = lf[node] - @durations[node]
      end
      [ls, lf]
    end

    def build_payload(order, es, ef, ls, lf, project_duration)
      tasks = {}
      critical = []
      order.each do |node|
        total_float = ls[node] - es[node]
        tasks[node] = { es: es[node], ef: ef[node], ls: ls[node], lf: lf[node], total_float: }
        # A project of duration 0 has no meaningful critical path; unscheduled
        # nodes are never critical (their 0 duration is an assumption).
        next if @unscheduled.include?(node) || project_duration.zero?

        critical << node if total_float.zero?
      end

      critical_set = critical.to_set
      critical_parents = @parents.select do |parent|
        leaf_descendants(parent).any? { |leaf| critical_set.include?(leaf) }
      end

      success(
        project_duration:,
        critical_ids: critical,
        critical_parent_ids: critical_parents,
        unscheduled_ids: @unscheduled.to_a,
        tasks:
      )
    end

    # ----------------------------------------------------------------- helpers

    def empty_payload
      { project_duration: 0, critical_ids: [], critical_parent_ids: [], unscheduled_ids: [], tasks: {} }
    end

    def success(payload) = Result.new(success: true, payload:)

    def failure(key, **args) = Result.new(success: false, error_key: key, error_args: args)
  end
end
