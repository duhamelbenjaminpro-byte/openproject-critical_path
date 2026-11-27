# frozen_string_literal: true

#-- copyright
# openproject-critical_path — Critical Path Method for OpenProject
# Copyright (C) 2026 the openproject-critical_path contributors
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 3.
# See the LICENSE file for details.
#++

Rails.application.routes.draw do
  # JSON endpoint called by the Gantt toggle (see app/controllers/critical_path_controller.rb)
  get "projects/:project_id/critical_path",
      to: "critical_path#show",
      as: :project_critical_path,
      defaults: { format: :json }
end
