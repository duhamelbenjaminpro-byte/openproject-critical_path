# frozen_string_literal: true

#-- copyright
# openproject-critical_path — Critical Path Method for OpenProject
# Copyright (C) 2026 the openproject-critical_path contributors
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License version 3.
# See the LICENSE file for details.
#++

module OpenProject
  # Namespace of the plugin. The Rails engine does the actual registration.
  module CriticalPath
    VERSION = "1.1.0"

    require "open_project/critical_path/engine"
  end
end
