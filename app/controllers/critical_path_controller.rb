# frozen_string_literal: true

#-- copyright
# openproject-critical_path — Critical Path Method for OpenProject
# Copyright (C) 2026 the openproject-critical_path contributors
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 3.
# See the LICENSE file for details.
#++

# JSON endpoint used by the Gantt toggle:
#
#   GET /projects/:project_id/critical_path
#
# Access control (both are required):
# * the "Critical path" module must be enabled in the project;
# * the user must have the :view_critical_path permission in the project.
# Both checks are performed by OpenProject's standard +authorize+ filter.
class CriticalPathController < ApplicationController
  before_action :find_project_by_project_id
  before_action :authorize

  # Protects the server against request floods (Rails >= 7.2 built-in).
  # Results are also cached (see CriticalPath::CalculationService).
  rate_limit to: 20,
             within: 1.minute,
             by: -> { "critical_path:#{User.current.id}" },
             with: -> {
               render json: { error: I18n.t("critical_path.errors.rate_limited") },
                      status: :too_many_requests
             }

  def show
    result = ::CriticalPath::CalculationService
               .new(project: @project, user: current_user)
               .call

    if result.success?
      render json: result.payload
    else
      # Functional message only: no stack trace or internal detail is exposed.
      render json: { error: result.error }, status: :unprocessable_entity
    end
  end
end
