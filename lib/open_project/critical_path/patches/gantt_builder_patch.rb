# frozen_string_literal: true

#-- copyright
# openproject-critical_path — Critical Path Method for OpenProject
# Copyright (C) 2026 the openproject-critical_path contributors
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 3.
# See the LICENSE file for details.
#++

module OpenProject::CriticalPath
  module Patches
    # Colours the critical path in OpenProject's PDF export in "Gantt" mode.
    #
    # Hook points (OpenProject 17.x): Exports::PDF::Components::Gantt::GanttBuilder
    # * #build         - called once per export: the critical path is computed here
    # * #wp_type_color - returns the colour (hex without "#") of each bar/milestone
    #
    # Only projects where the module is enabled AND the exporting user has the
    # permission are coloured (see CriticalPath::ExportHighlighter).
    module GanttBuilderPatch
      CRITICAL_COLOR        = "E53935" # critical task / milestone: bright red
      CRITICAL_PARENT_COLOR = "EF9A9A" # summary containing a critical task: light red

      def build(work_packages, id_wp_meta_map, query)
        @critical_path_map = ::CriticalPath::ExportHighlighter.compute(work_packages, User.current)
        super
      end

      private

      def wp_type_color(work_package)
        case @critical_path_map&.[](work_package.id)
        when :critical then CRITICAL_COLOR
        when :parent   then CRITICAL_PARENT_COLOR
        else super
        end
      end
    end
  end
end
