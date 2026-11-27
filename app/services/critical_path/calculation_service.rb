# frozen_string_literal: true

#-- copyright
# openproject-critical_path — Critical Path Method for OpenProject
# Copyright (C) 2026 the openproject-critical_path contributors
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 3.
# See the LICENSE file for details.
#++

module CriticalPath
  # Loads the work packages and relations of a project from the database and
  # runs the pure CPM engine (CriticalPath::Cpm) on them.
  #
  # Security:
  # * Only work packages VISIBLE to +user+ are taken into account
  #   (WorkPackage.visible), and relations are filtered on both ends.
  #   The result never reveals anything the user could not already see.
  # * Hard limits protect the server (MAX_*) and results are cached
  #   (see #call) so that repeated calls stay cheap.
  #
  # Time unit: OpenProject "duration" field = working days. When a work package
  # has no duration but has both dates, the calendar span is used as a fallback.
  class CalculationService
    MAX_NODES          = 5_000
    MAX_RELATIONS      = 20_000
    MAX_EXPANDED_EDGES = 100_000
    CACHE_TTL          = 5.minutes
    CACHE_VERSION      = "v1"

    Result = Struct.new(:success, :payload, :error, keyword_init: true) do
      def success? = success
    end

    # Relation lag column: "delay" in older OpenProject versions, "lag" in newer
    # ones. Resolved at runtime (NOT at class load): asset precompilation in
    # Docker runs without a real database.
    def self.lag_column
      Relation.column_names.include?("lag") ? :lag : :delay
    end

    def initialize(project:, user:)
      @project = project
      @user    = user
    end

    # @return [Result] payload as documented in CriticalPath::Cpm, plus :computed_at
    def call
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      # Only successful payloads are cached; errors are recomputed.
      cached = true
      payload = Rails.cache.fetch(cache_key, expires_in: CACHE_TTL) do
        cached = false
        result = compute
        return log_and_return(result, started, cached: false) unless result.success?

        result.payload
      end

      log_and_return(Result.new(success: true, payload:), started, cached:)
    end

    private

    def compute
      scope = WorkPackage.visible(@user).where(project_id: @project.id)
      rows  = scope.limit(MAX_NODES + 1)
                   .pluck(:id, :parent_id, :duration, :start_date, :due_date)
      return failure(:too_many_work_packages, max: MAX_NODES) if rows.size > MAX_NODES

      relations = load_relations(scope)
      return failure(:too_many_relations, max: MAX_RELATIONS) if relations.size > MAX_RELATIONS

      nodes = rows.to_h do |id, parent_id, duration, start_date, due_date|
        [id, { parent_id:, duration: duration_for(duration, start_date, due_date) }]
      end

      cpm = Cpm.new(nodes:, relations:, max_expanded_edges: MAX_EXPANDED_EDGES).call
      return failure(cpm.error_key, **cpm.error_args.to_h) unless cpm.success?

      Result.new(success: true, payload: cpm.payload.merge(computed_at: Time.current.iso8601))
    end

    # OpenProject stores "A follows B" as from_id = A (successor), to_id = B
    # (predecessor). "precedes" relations are normalised to "follows".
    # @return [Array<Array(Integer, Integer, Integer)>] [predecessor, successor, lag]
    def load_relations(scope)
      visible_ids = scope.select(:id) # sub-query, no giant IN (...) list
      Relation
        .where(relation_type: Relation::TYPE_FOLLOWS, from_id: visible_ids, to_id: visible_ids)
        .limit(MAX_RELATIONS + 1)
        .pluck(:to_id, :from_id, self.class.lag_column)
        .map { |pred, succ, lag| [pred, succ, lag.to_i] }
    end

    def duration_for(duration, start_date, due_date)
      return [duration.to_i, 0].max if duration
      return (due_date - start_date).to_i + 1 if start_date && due_date

      nil # unscheduled
    end

    # The key changes whenever a work package or a "follows" relation of the
    # project changes. The user id is part of the key because visibility (and
    # therefore the result) depends on the user.
    def cache_key
      work_packages = WorkPackage.where(project_id: @project.id)
      relations = Relation.where(relation_type: Relation::TYPE_FOLLOWS, from_id: work_packages.select(:id))
      fingerprint = [
        work_packages.count, work_packages.maximum(:updated_at)&.to_f,
        relations.count, relations.maximum(:id), relations.sum(self.class.lag_column)
      ].join(":")

      ["critical_path", CACHE_VERSION, @project.id, @user.id, Digest::SHA256.hexdigest(fingerprint)]
    end

    def failure(key, **args)
      Result.new(success: false, error: I18n.t("critical_path.errors.#{key}", **args))
    end

    # Audit trail without personal data: ids, counters and timings only.
    def log_and_return(result, started, cached:)
      ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      Rails.logger.info(
        "[critical_path] project_id=#{@project.id} user_id=#{@user.id} success=#{result.success?} " \
        "cached=#{cached} critical=#{result.payload&.dig(:critical_ids)&.size} duration_ms=#{ms}"
      )
      result
    end
  end
end
