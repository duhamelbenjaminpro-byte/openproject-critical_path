#!/usr/bin/env bash
# =============================================================================
#  op-auto-update.sh — unattended MINOR/PATCH updates of an OpenProject
#  "all-in-one" Docker Compose installation, rebuilding the local image that
#  embeds the openproject-critical_path plugin.
#
#  Part of openproject-critical_path (GPL-3.0). Use at your own risk: test it
#  manually first, and keep independent backups.
#
#  Usage (as root):
#    op-auto-update.sh              update if needed (nightly mode)
#    op-auto-update.sh --check      tell whether something would be done (exit 10)
#    op-auto-update.sh --force      rebuild and redeploy even if up to date
#    op-auto-update.sh --rollback   go back to the previous image + backup
#
#  What it does:
#    - follows the floating tag "openproject/openproject:<MAJOR>", so only
#      minor/patch releases arrive automatically; a new MAJOR only triggers an
#      alert (once) and is never installed;
#    - rebuilds the image when the base image OR the plugin source changed;
#    - quarantine: a new base image is installed only once it is MIN_AGE_DAYS old;
#    - builds and verifies BEFORE stopping anything (a failed build never
#      touches production);
#    - cold backup of the data directory, health check, automatic rollback;
#    - optional encrypted off-site copy of the backup (age + rsync).
#
#  Exit codes: 0 ok/up to date · 1 error · 2 failure + rollback · 10 (--check) update available
# =============================================================================
set -Eeuo pipefail
umask 027
export LC_ALL=C

# ------------------------------- Settings ------------------------------------
# Every value can be overridden in the config file (see op-auto-update.conf.example).
CONFIG_FILE="${OP_AUTO_UPDATE_CONF:-/etc/op-auto-update.conf}"

COMPOSE_DIR="/opt/openproject"                   # docker-compose.yml + .env
BUILD_DIR="/opt/openproject-critical_path"       # clone of the plugin repository
DOCKERFILE="docker/Dockerfile"                   # relative to BUILD_DIR
SERVICE="openproject"                            # compose service name
OP_MAJOR=17                                      # major version followed automatically
BASE_REPO="openproject/openproject"
IMAGE="openproject-cp"                           # local image (compose: openproject-cp:<MAJOR>)
DATA_DIR="/var/lib/openproject"                  # bind-mounted data (pgdata + assets)
BACKUP_DIR="/root/openproject-backups"
KEEP_BACKUPS=2
HEALTH_URL="http://localhost:8080/health_checks/default"
HEALTH_TIMEOUT=900
AUTO_ROLLBACK=true
MIN_AGE_DAYS=3                                   # quarantine for new upstream images
MIN_FREE_GB_BUILD=15
PLUGIN_ASSET_MARKER="op-critical-path-toggle"    # string present in the compiled JS
LOG_FILE="/var/log/op-auto-update.log"
BUILD_LOG_DIR="/var/log/op-auto-update"
MAIL_TO=""                                       # needs a working "mail" command
# Files you deliberately mount over application code (space separated).
# Any other bind mount targeting /app/ is refused.
ALLOWED_CODE_MOUNTS=""
# Optional encrypted off-site backup copy (both must be set, needs "age" + rsync/ssh)
AGE_RECIPIENT=""                                 # age PUBLIC key, e.g. age1...
OFFSITE_TARGET=""                                # e.g. backup@nas:/srv/backups/openproject/
# ------------------------------------------------------------------------------

MODE="update"

log()    { echo "[$(date '+%F %T')] $*" | tee -a "$LOG_FILE" >&2; }
notify() {                                       # important message: log + syslog + mail
  log "$*"
  logger -t op-auto-update -- "$*" 2>/dev/null || true
  if [[ -n $MAIL_TO ]] && command -v mail >/dev/null; then
    echo "$*" | mail -s "[$(hostname -s)] OpenProject update" "$MAIL_TO" || true
  fi
}
fail()   { notify "ERROR: $*"; exit 1; }
trap 'notify "Unexpected error at line $LINENO: $BASH_COMMAND"' ERR

# Files run as root must be owned by root and not writable by anyone else.
assert_root_only() {
  local bad
  bad=$(find "$@" \( ! -user root -o -perm -g+w -o -perm -o+w \) -print -quit)
  [[ -z $bad ]] || fail "$bad must be owned by root and not writable by group/others"
}

# ------------------------------ Arguments ------------------------------------
case "${1:-}" in
  "")          ;;
  --check)     MODE="check" ;;
  --force)     MODE="force" ;;
  --rollback)  MODE="rollback" ;;
  -h|--help)   sed -n '2,30p' "$0"; exit 0 ;;
  *)           echo "Unknown option: $1" >&2; exit 1 ;;
esac

[[ $EUID -eq 0 ]] || { echo "Run as root (access to the Docker socket)." >&2; exit 1; }

if [[ -f $CONFIG_FILE ]]; then
  assert_root_only "$CONFIG_FILE"
  # shellcheck source=/dev/null
  source "$CONFIG_FILE"
fi

readonly TARGET="$IMAGE:$OP_MAJOR" PREVIOUS="$IMAGE:previous" CANDIDATE="$IMAGE:candidate"

dc()     { docker compose --project-directory "$COMPOSE_DIR" "$@"; }
label()  {                                       # label of a local image (empty if missing)
  local value
  value=$(docker image inspect --format "{{ index .Config.Labels \"$2\" }}" "$1" 2>/dev/null || true)
  [[ $value == "<no value>" ]] && value=""
  printf '%s' "$value"
}

# Fingerprint of the plugin source (git metadata excluded)
plugin_hash() {
  (cd "$BUILD_DIR" && find . -type f ! -path './.git/*' -print0 | sort -z | xargs -0 sha256sum) \
    | sha256sum | cut -d' ' -f1
}

# X.Y.Z read from the image code (information + major version check)
image_version() {
  docker run --rm --network none --entrypoint /bin/sh "$1" -c \
    "awk -F'= *' '/MAJOR *=|MINOR *=|PATCH *=/{gsub(/[^0-9]/,\"\",\$2); printf \"%s.\", \$2}' /app/lib/open_project/version.rb" \
    2>/dev/null | sed 's/\.$//' || true
}

wait_healthy() {
  local elapsed=0
  sleep 20
  until curl -fsS --max-time 5 -o /dev/null "$HEALTH_URL" 2>/dev/null; do
    (( elapsed >= HEALTH_TIMEOUT )) && return 1
    sleep 10; elapsed=$((elapsed + 10))
  done
  log "OpenProject answers (~$((elapsed + 20))s)."
}

latest_backup() {
  find "$BACKUP_DIR" -maxdepth 1 -name 'openproject-*.tar.gz' -printf '%T@ %p\n' | sort -nr | head -n1 | cut -d' ' -f2-
}

restore() {                                      # $1 = archive to restore
  local backup=$1 failed_dir
  [[ -s $backup ]] || { notify "Rollback impossible: backup not found"; return 1; }
  docker image inspect "$PREVIOUS" >/dev/null 2>&1 || { notify "Rollback impossible: $PREVIOUS missing"; return 1; }
  notify "Rollback: restoring $backup and the previous image"
  dc down >>"$LOG_FILE" 2>&1 || true
  # Nothing is deleted: the data of the failed attempt is kept for analysis.
  failed_dir="${DATA_DIR}.failed-$(date +%F_%H%M)"
  mv "$DATA_DIR" "$failed_dir"
  tar xzf "$backup" -C / --numeric-owner 2>>"$LOG_FILE" \
    || { notify "Extraction FAILED: failed data kept in $failed_dir. MANUAL ACTION REQUIRED."; return 1; }
  docker tag "$PREVIOUS" "$TARGET"
  dc up -d >>"$LOG_FILE" 2>&1
  if wait_healthy; then
    notify "Rollback done. Data of the failed attempt kept in $failed_dir (delete it after analysis)."
    return 0
  fi
  notify "Rollback done but OpenProject does not answer: MANUAL ACTION REQUIRED."
  return 1
}

offsite_copy() {                                 # $1 = archive
  [[ -n $AGE_RECIPIENT && -n $OFFSITE_TARGET ]] || return 0
  command -v age >/dev/null || { notify "WARNING: 'age' not installed, no off-site copy"; return 0; }
  if age -r "$AGE_RECIPIENT" -o "$1.age" "$1" \
     && rsync -a --timeout=600 -e "ssh -o BatchMode=yes -o StrictHostKeyChecking=yes" "$1.age" "$OFFSITE_TARGET"; then
    log "Encrypted off-site copy sent."
  else
    notify "WARNING: off-site copy of $1 failed (local backup kept)."
  fi
  rm -f "$1.age"
}

# ---------------------------- 1. Checks ---------------------------------------
mkdir -p "$BACKUP_DIR" "$BUILD_LOG_DIR"; chmod 700 "$BACKUP_DIR"; chmod 750 "$BUILD_LOG_DIR"

exec 9>/run/lock/op-auto-update.lock
flock -n 9 || fail "Another update is already running."

for c in docker jq curl tar flock sha256sum; do command -v "$c" >/dev/null || fail "Missing command: $c"; done
[[ -f $COMPOSE_DIR/docker-compose.yml || -f $COMPOSE_DIR/compose.yaml ]] || fail "No compose file in $COMPOSE_DIR"
[[ -d $DATA_DIR ]]                       || fail "Data directory $DATA_DIR not found"
[[ -f $BUILD_DIR/$DOCKERFILE ]]          || fail "$BUILD_DIR/$DOCKERFILE not found"

# The build context ends up in production and is built as root.
assert_root_only "$BUILD_DIR"

# The compose file must use the locally built image.
dc config --images | grep -qxF "$TARGET" || fail "docker-compose.yml must use 'image: $TARGET'"

# Bind mounts over application code (/app/...): only ALLOWED_CODE_MOUNTS are
# accepted, and their source file must be root-owned and not writable by others
# (it is executed by the application). A fingerprint is logged on every run.
while IFS=$'\t' read -r src mnt; do
  [[ -n $mnt ]] || continue
  [[ " $ALLOWED_CODE_MOUNTS " == *" $mnt "* ]] \
    || fail "Bind mount over application code not allowed: $mnt (add it to ALLOWED_CODE_MOUNTS if intended)."
  [[ -f $src ]] || fail "Source of bind mount not found: $src"
  assert_root_only "$src"
  log "Info: allowed mount over application code: $mnt ($(sha256sum "$src" | cut -c1-16))"
done < <(dc config --format json | jq -r --arg s "$SERVICE" \
  '.services[$s].volumes[]? | select((.target // "") | startswith("/app/")) | [(.source // ""), .target] | @tsv')

# --------------------------- Manual rollback -----------------------------------
if [[ $MODE == rollback ]]; then
  backup=$(latest_backup)
  echo "Back to $PREVIOUS with backup: ${backup:-<none>}"
  echo "Data entered since that backup will be LOST. Type YES to confirm:"
  read -r answer; [[ $answer == YES ]] || fail "Rollback cancelled."
  restore "$backup" || exit 1
  exit 0
fi

log "===== Checking OpenProject updates (mode: $MODE) ====="

# ----------------------- 2. New major version alert ----------------------------
for (( m = OP_MAJOR + 1; m <= OP_MAJOR + 3; m++ )); do
  if curl -fsS --max-time 15 -o /dev/null "https://hub.docker.com/v2/repositories/$BASE_REPO/tags/$m" 2>/dev/null; then
    marker="$BACKUP_DIR/.major_${m}_notified"
    msg="OpenProject $m is available (following $OP_MAJOR.x). MANUAL upgrade: read the release notes, check the plugin, then set OP_MAJOR=$m and 'image: $IMAGE:$m' in docker-compose.yml."
    if [[ ! -f $marker ]]; then notify "ATTENTION: $msg"; touch "$marker"; else log "Reminder: $msg"; fi
  fi
done

# ------------------------- 3. Rebuild needed? ----------------------------------
log "Pulling $BASE_REPO:$OP_MAJOR (service still running)..."
docker pull -q "$BASE_REPO:$OP_MAJOR" >>"$LOG_FILE" 2>&1 || fail "Pull failed, nothing was stopped."

base_digest=$(docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$BASE_REPO:$OP_MAJOR" \
              | grep -m1 -E "^${BASE_REPO}@sha256:[a-f0-9]{64}$" || true)
[[ -n $base_digest ]] || fail "No digest found for $BASE_REPO:$OP_MAJOR"
base_version=$(image_version "$BASE_REPO:$OP_MAJOR")
if [[ -z $base_version ]]; then
  log "Info: exact version not readable in the image, major check skipped."; base_version="$OP_MAJOR.x"
elif [[ ${base_version%%.*} != "$OP_MAJOR" ]]; then
  fail "Pulled base announces version $base_version, inconsistent with OP_MAJOR=$OP_MAJOR"
fi

new_hash=$(plugin_hash)
cur_digest=$(label "$TARGET" op.base.digest)
cur_hash=$(label "$TARGET" op.plugin.hash)
cur_version=$(label "$TARGET" op.version)

# Quarantine: leave the community a few days to spot a broken/compromised release.
if [[ -n $cur_digest && $cur_digest != "$base_digest" && $MODE != force ]]; then
  created=$(docker image inspect --format '{{.Created}}' "$BASE_REPO:$OP_MAJOR")
  age_days=$(( ( $(date +%s) - $(date -d "$created" +%s 2>/dev/null || date +%s) ) / 86400 ))
  if (( age_days < MIN_AGE_DAYS )); then
    log "New base image $base_version is ${age_days} day(s) old (< ${MIN_AGE_DAYS}): quarantine."
    # A plugin change can still be deployed on the CURRENT base image.
    base_digest=$cur_digest; base_version=$cur_version
  fi
fi

log "Installed: ${cur_version:-<image $TARGET missing>} · Target: $base_version"
reasons=()
[[ $cur_digest == "$base_digest" ]] || reasons+=("new OpenProject image ($base_version)")
[[ $cur_hash   == "$new_hash"    ]] || reasons+=("plugin source changed")
[[ $MODE == force ]]               && reasons+=("--force")

if (( ${#reasons[@]} == 0 )); then log "Up to date, nothing to do."; exit 0; fi
log "Update needed: ${reasons[*]}"
[[ $MODE == check ]] && exit 10

# -------------------- 4. Build + verify (production still running) -----------
root_dir=$(docker info -f '{{.DockerRootDir}}' 2>/dev/null || echo /var/lib/docker)
free_kb=$(df -Pk "$root_dir" | awk 'NR==2 {print $4}')
(( free_kb >= MIN_FREE_GB_BUILD * 1024 * 1024 )) || fail "Less than ${MIN_FREE_GB_BUILD} GB free on $root_dir for the build."

build_log="$BUILD_LOG_DIR/build-${base_version}-$(date +%F_%H%M).log"
log "Building the image with the plugin (15-40 min), log: $build_log"
if ! docker build \
      -f "$BUILD_DIR/$DOCKERFILE" \
      --build-arg "OP_BASE=$base_digest" \
      --label "op.base.digest=$base_digest" \
      --label "op.plugin.hash=$new_hash" \
      --label "op.version=$base_version" \
      -t "$CANDIDATE" "$BUILD_DIR" >"$build_log" 2>&1; then
  docker image rm "$CANDIDATE" >/dev/null 2>&1 || true
  fail "Build failed (see $build_log). Production unchanged: the plugin may be incompatible with $base_version."
fi

if ! docker run --rm --network none --entrypoint /bin/sh "$CANDIDATE" \
       -c 'grep -rqsF -- "$1" /app/public/assets' _ "$PLUGIN_ASSET_MARKER"; then
  docker image rm "$CANDIDATE" >/dev/null 2>&1 || true
  fail "Plugin missing from the compiled frontend. Production unchanged."
fi
log "Candidate image built and verified."

# ----------------------- 5. Stop + cold backup --------------------------------
need_kb=$(du -sk "$DATA_DIR" | cut -f1)
free_kb=$(df -Pk "$BACKUP_DIR" | awk 'NR==2 {print $4}')
(( free_kb > need_kb * 2 )) || fail "Not enough space for backup + possible restore ($((need_kb * 2 / 1024)) MB needed)."

# The image actually running is the rollback point.
running_id=$(docker inspect --format '{{.Image}}' "$(dc ps -q "$SERVICE" 2>/dev/null | head -n1)" 2>/dev/null || true)
if [[ -n $running_id ]]; then docker tag "$running_id" "$PREVIOUS"
elif docker image inspect "$TARGET" >/dev/null 2>&1; then docker tag "$TARGET" "$PREVIOUS"
fi

log "Stopping the container..."
dc down >>"$LOG_FILE" 2>&1

backup_file="$BACKUP_DIR/openproject-$(date +%F_%H%M).tar.gz"
log "Backup to $backup_file ..."
if ! tar czf "$backup_file" --numeric-owner -C / "${DATA_DIR#/}" 2>>"$LOG_FILE"; then
  rm -f "$backup_file"
  log "Backup failed: restarting the previous version."
  dc up -d >>"$LOG_FILE" 2>&1
  fail "Backup impossible, update cancelled."
fi
chmod 600 "$backup_file"
offsite_copy "$backup_file"

# ---------------------- 6. Deploy + health check -------------------------------
docker tag "$CANDIDATE" "$TARGET"
docker image rm "$CANDIDATE" >/dev/null 2>&1 || true

log "Starting the new version (migrations running)..."
if ! dc up -d >>"$LOG_FILE" 2>&1 || ! wait_healthy; then
  notify "The new version does not answer after ${HEALTH_TIMEOUT}s (docker compose logs --tail=200 $SERVICE)."
  if [[ $AUTO_ROLLBACK == true ]]; then restore "$backup_file" || true
  else notify "AUTO_ROLLBACK=false: run '$0 --rollback' if needed."; fi
  exit 2
fi
notify "OpenProject updated: ${cur_version:-?} -> $base_version (${reasons[*]})."

# ------------------------------ 7. Cleanup -------------------------------------
mapfile -t old_backups < <(find "$BACKUP_DIR" -maxdepth 1 -name 'openproject-*.tar.gz' -printf '%T@ %p\n' \
                            | sort -nr | tail -n +$((KEEP_BACKUPS + 1)) | cut -d' ' -f2-)
(( ${#old_backups[@]} == 0 )) || rm -f -- "${old_backups[@]}"
docker image prune -f >>"$LOG_FILE" 2>&1 || true
docker builder prune -f --filter until=168h >>"$LOG_FILE" 2>&1 || true
log "Backups kept: $KEEP_BACKUPS. Rollback image: $PREVIOUS."
log "===== Update finished ====="
