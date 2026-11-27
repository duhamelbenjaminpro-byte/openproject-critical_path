#!/usr/bin/env bash
# =============================================================================
#  enable-everywhere.sh — enable the "Critical path" module everywhere:
#    1. on every existing project (templates included);
#    2. by default on new projects;
#    3. "View critical path" permission for every NON-builtin project role that
#       can already view work packages (the "Non member" and "Anonymous"
#       builtin roles are deliberately excluded: least privilege).
#  Idempotent: safe to run again (e.g. after creating a new role).
#
#  Usage (as root):
#    enable-everywhere.sh docker [container]   # Docker all-in-one (default container: openproject)
#    enable-everywhere.sh package              # DEB/RPM packaged installation
#
#  Part of openproject-critical_path (GPL-3.0).
# =============================================================================
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }

read -r -d '' RUBY_CODE <<'RUBY' || true
mod = "critical_path"

# 1. Existing projects
added = 0
Project.find_each do |project|
  next if EnabledModule.exists?(project_id: project.id, name: mod)

  EnabledModule.create!(project_id: project.id, name: mod)
  added += 1
end
puts "Module enabled on #{added} project(s) (#{Project.count} in total)."

# 2. New projects
defaults = Array(Setting.default_projects_modules).map(&:to_s)
if defaults.include?(mod)
  puts "Already enabled by default for new projects."
else
  Setting.default_projects_modules = defaults + [mod]
  puts "Enabled by default for new projects."
end

# 3. Permission for real (non-builtin) roles that can view work packages
ProjectRole.find_each do |role|
  if role.builtin?
    # Remove it from builtin roles if an older version of this script added it.
    if role.permissions.include?(:view_critical_path)
      role.remove_permission!(:view_critical_path)
      puts "Permission removed from builtin role: #{role.name}"
    end
    next
  end
  next unless role.permissions.include?(:view_work_packages)
  next if role.permissions.include?(:view_critical_path)

  role.add_permission!(:view_critical_path)
  puts "Permission added to role: #{role.name}"
end
puts "Done."
RUBY

case "${1:-}" in
  docker)
    container="${2:-openproject}"
    [[ $container =~ ^[A-Za-z0-9_.-]+$ ]] || { echo "Invalid container name" >&2; exit 1; }
    printf '%s\n' "$RUBY_CODE" | docker exec -i -u app "$container" bash -c 'cat > /tmp/op_cp_enable.rb'
    docker exec -u app -w /app "$container" bundle exec rails runner /tmp/op_cp_enable.rb
    docker exec -u app "$container" rm -f /tmp/op_cp_enable.rb
    ;;
  package)
    tmp=$(mktemp /tmp/op_cp_enable.XXXXXX.rb)
    trap 'rm -f "$tmp"' EXIT
    printf '%s\n' "$RUBY_CODE" > "$tmp"
    chmod 644 "$tmp"
    openproject run bundle exec rails runner "$tmp"
    ;;
  *)
    sed -n '2,17p' "$0"; exit 1 ;;
esac
