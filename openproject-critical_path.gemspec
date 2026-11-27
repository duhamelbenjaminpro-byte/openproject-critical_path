# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name        = "openproject-critical_path"
  s.version     = "1.1.0" # keep in sync with OpenProject::CriticalPath::VERSION and CHANGELOG.md
  s.authors     = ["openproject-critical_path contributors"]
  s.summary     = "Critical Path Method (CPM) for the OpenProject Gantt chart"
  s.description = "Adds a 'Show critical path' toggle to the OpenProject Gantt view, " \
                  "highlights the critical tasks (total float = 0) and colours them in the PDF Gantt export."
  s.homepage    = "https://github.com/duhamelbenjaminpro-byte/openproject-critical_path"
  s.license     = "GPL-3.0-only"

  s.files = Dir["{app,config,frontend,lib}/**/*"] + %w[README.md LICENSE CHANGELOG.md]

  s.required_ruby_version = ">= 3.2"
  s.metadata = {
    "source_code_uri" => s.homepage,
    "changelog_uri" => "#{s.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{s.homepage}/issues",
    "rubygems_mfa_required" => "true"
  }
  # No runtime dependency: everything comes from OpenProject itself.
end
