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
  # Builds, for an export, the map { work_package_id => :critical | :parent }.
  #
  # * Only for projects where the "Critical path" module is enabled AND where the
  #   exporting user has the :view_critical_path permission.
  # * Never raises: if anything goes wrong, the export is produced normally,
  #   without colours (a warning is logged).
  class ExportHighlighter
    MAX_PROJECTS = 20

    def self.compute(work_packages, user)
      new(work_packages, user).call
    end

    def initialize(work_packages, user)
      @work_packages = work_packages
      @user = user
    end

    def call
      project_ids = @work_packages.map(&:project_id).uniq.first(MAX_PROJECTS)

      Project.where(id: project_ids).each_with_object({}) do |project, map|
        next unless project.module_enabled?(:critical_path)
        next unless @user.allowed_in_project?(:view_critical_path, project)

        result = CalculationService.new(project:, user: @user).call
        next unless result.success?

        result.payload[:critical_parent_ids].each { |id| map[id] = :parent }
        result.payload[:critical_ids].each { |id| map[id] = :critical }
      end
    rescue StandardError => e
      Rails.logger.warn("[critical_path] export colouring skipped: #{e.class}")
      {}
    end
  end
end
