# frozen_string_literal: true

#-- copyright
# openproject-critical_path — Critical Path Method for OpenProject
# Copyright (C) 2026 the openproject-critical_path contributors
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 3.
# See the LICENSE file for details.
#++

require "open_project/plugins"

module OpenProject::CriticalPath
  # Registers the plugin in OpenProject:
  # * a project module "Critical path" (Project settings > Modules);
  # * a permission "View critical path" (Administration > Roles and permissions);
  # * the PDF Gantt export colouring (see Patches::GanttBuilderPatch).
  #
  # Routes are in config/routes.rb, translations in config/locales,
  # the Angular frontend in frontend/module (linked at build time by
  # "rake openproject:plugins:register_frontend").
  class Engine < ::Rails::Engine
    engine_name :openproject_critical_path

    include OpenProject::Plugins::ActsAsOpEngine

    register "openproject-critical_path",
             author_url: "https://github.com/duhamelbenjaminpro-byte/openproject-critical_path",
             bundled: false do
      project_module :critical_path do
        permission :view_critical_path,
                   { critical_path: %i[show] },
                   permissible_on: :project,
                   dependencies: :view_work_packages
      end
    end

    # Critical path colouring in the PDF Gantt export.
    # If the class disappears in a future OpenProject version, the plugin keeps
    # working without this feature (a warning is logged).
    config.to_prepare do
      builder = "Exports::PDF::Components::Gantt::GanttBuilder".safe_constantize
      patch = OpenProject::CriticalPath::Patches::GanttBuilderPatch
      if builder.nil?
        Rails.logger.warn("[critical_path] GanttBuilder not found: PDF export will not be coloured")
      elsif !(builder < patch)
        builder.prepend(patch)
      end
    end
  end
end
