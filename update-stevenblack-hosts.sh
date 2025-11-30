#!/usr/bin/env bash
set -euo pipefail

VERSION="1.0.3"

###############################################################################
# update-stevenblack-hosts.sh
#
# Manages /etc/hosts using the StevenBlack/hosts list, with:
#   - A LOCAL UNMANAGED block at the top that you fully control and which is
#     preserved across updates.
#   - A MANAGED block sourced from StevenBlack/hosts that is auto-updated.
#   - Local edits to the MANAGED block (non-comment lines) tracked and merged
#     forward relative to the last upstream version.
#
# IMPORTANT:
#   - Must be run as root (sudo or launchd).
#   - State is stored in: /usr/local/stevenblack-hosts
###############################################################################

# Upstream source
URL="https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"

# Paths
SCRIPT_PATH="/usr/local/bin/update-stevenblack-hosts.sh"
SAFE_DIR="/usr/local/stevenblack-hosts"
ORIGINAL_FILE="${SAFE_DIR}/hosts.original"        # last raw upstream hosts
ETC_HOSTS="/etc/hosts"
PLIST_PATH="/Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist"

# Temporary / state files
UPSTREAM_TMP="${SAFE_DIR}/hosts.downloaded"
MERGED_MANAGED_BASE="${SAFE_DIR}/hosts.managed.merged"
UNMANAGED_TMP="${SAFE_DIR}/unmanaged.tmp"
MANAGED_TMP="${SAFE_DIR}/managed.tmp"
PREV_ORIGINAL_NORM="${SAFE_DIR}/prev_original.norm"
CURRENT_MANAGED_NORM="${SAFE_DIR}/current_managed.norm"
PLUS_DIFF="${SAFE_DIR}/plus.diff"
MINUS_DIFF="${SAFE_DIR}/minus.diff"

# Backup path template
BACKUP_FILE="${SAFE_DIR}/hosts.backup.$(date +%Y%m%d-%H%M%S)"

# Markers for sections in /etc/hosts
UNMANAGED_BEGIN="# ==== LOCAL UNMANAGED HOSTS (PERSISTED ACROSS UPDATES) - BEGIN ===="
UNMANAGED_END="# ==== LOCAL UNMANAGED HOSTS (PERSISTED ACROSS UPDATES) - END ===="

MANAGED_BEGIN="# ==== MANAGED STEVENBLACK HOSTS SECTION - BEGIN (AUTO-GENERATED) ===="
MANAGED_END="# ==== MANAGED STEVENBLACK HOSTS SECTION - END (AUTO-GENERATED) ===="

###############################################################################
# Ensure we are root
###############################################################################
if [ "$(id -u)" -ne 0 ]; then
  echo "ERROR: This script must be run as root. Use: sudo ${SCRIPT_PATH}" >&2
  exit 1
fi

echo "[*] update-stevenblack-hosts.sh version ${VERSION}"
echo

###############################################################################
# Prep state directory
###############################################################################
mkdir -p "$SAFE_DIR"
chown root:wheel "$SAFE_DIR" 2>/dev/null || true
chmod 755 "$SAFE_DIR" 2>/dev/null || true

###############################################################################
# Download latest upstream hosts
###############################################################################
echo "[*] Downloading latest hosts from ${URL}…"
if ! curl -fsSL "$URL" -o "$UPSTREAM_TMP"; then
  echo "ERROR: Failed to download ${URL}. Leaving ${ETC_HOSTS} unchanged." >&2
  exit 1
fi

###############################################################################
# Helper: documentation header for managed block
###############################################################################
managed_header() {
  cat <<EOF
${MANAGED_BEGIN}
#
# This section is automatically managed by:
#   ${SCRIPT_PATH}
#
# Source: ${URL}
# State directory: ${SAFE_DIR}
#
# To change the update schedule or disable updates:
#   LaunchDaemon plist: ${PLIST_PATH}
#   - To disable: sudo launchctl unload "${PLIST_PATH}"
#                 sudo rm "${PLIST_PATH}"   (optional, to remove permanently)
#   - To edit schedule: sudo nano "${PLIST_PATH}"
#
# Local custom changes INSIDE this managed section (non-comment, non-blank
# lines) are tracked relative to the last upstream version and merged forward.
#
# For permanent custom entries, it is strongly recommended to use the
# UNMANAGED block at the top of this file instead.
#
EOF
}

###############################################################################
# Helper: extract unmanaged and managed sections from current /etc/hosts
###############################################################################
extract_sections() {
  if [ ! -f "$ETC_HOSTS" ]; then
    : > "$UNMANAGED_TMP"
    : > "$MANAGED_TMP"
    return
  fi

  # UNMANAGED: if markers exist, take content between them; otherwise lines
  # before MANAGED_BEGIN (or entire file if no managed marker yet).
  if grep -Fq "$UNMANAGED_BEGIN" "$ETC_HOSTS"; then
    awk -v begin="$UNMANAGED_BEGIN" -v end="$UNMANAGED_END" '
      BEGIN {inblock=0}
      index($0, begin) {inblock=1; next}
      index($0, end) {inblock=0; next}
      inblock {print}
    ' "$ETC_HOSTS" > "$UNMANAGED_TMP"
  else
    awk -v mbegin="$MANAGED_BEGIN" '
      index($0, mbegin) {exit}
      {print}
    ' "$ETC_HOSTS" > "$UNMANAGED_TMP"
  fi

  # MANAGED: if markers exist, take content between them; otherwise empty.
  if grep -Fq "$MANAGED_BEGIN" "$ETC_HOSTS"; then
    awk -v begin="$MANAGED_BEGIN" -v end="$MANAGED_END" '
      BEGIN {inblock=0}
      index($0, begin) {inblock=1; next}
      index($0, end) {inblock=0; exit}
      inblock {print}
    ' "$ETC_HOSTS" > "$MANAGED_TMP"
  else
    : > "$MANAGED_TMP"
  fi
}

###############################################################################
# FIRST RUN:
# - Triggered if ORIGINAL_FILE is missing.
# - We treat existing /etc/hosts content as "custom" and keep only lines that
#   are not part of the upstream list in the UNMANAGED block.
###############################################################################
first_run() {
  echo "[*] First run: initializing from current /etc/hosts and upstream."

  # Backup existing /etc/hosts if there is one
  if [ -f "$ETC_HOSTS" ]; then
    echo "[*] Backing up existing /etc/hosts to ${BACKUP_FILE}"
    cp "$ETC_HOSTS" "$BACKUP_FILE"
  else
    : > "$ETC_HOSTS"
  fi

  # Save upstream as canonical original for future diffs
  cp "$UPSTREAM_TMP" "$ORIGINAL_FILE"
  chmod 644 "$ORIGINAL_FILE" 2>/dev/null || true

  existing_norm="${SAFE_DIR}/existing_first_run.norm"
  upstream_norm="${SAFE_DIR}/upstream_first_run.norm"
  custom_lines="${SAFE_DIR}/unmanaged.first_run"

  # Normalize UNMANAGED_TMP: strip comments and blank lines, sort unique
  if [ -s "$UNMANAGED_TMP" ]; then
    grep -v '^[[:space:]]*#' "$UNMANAGED_TMP" | sed '/^[[:space:]]*$/d' | sort -u > "$existing_norm"
  else
    : > "$existing_norm"
  fi

  # Normalize upstream
  grep -v '^[[:space:]]*#' "$UPSTREAM_TMP" | sed '/^[[:space:]]*$/d' | sort -u > "$upstream_norm"

  # Custom = existing minus upstream (only keep lines not provided by upstream)
  if ! comm -23 "$existing_norm" "$upstream_norm" > "$custom_lines"; then
    : > "$custom_lines"
  fi

  # Build new /etc/hosts into temp
  NEW_HOSTS_TMP="$(mktemp /tmp/hosts.new.XXXXXX)"

  {
    echo "##"
    echo "## /etc/hosts is partially managed by:"
    echo "##   ${SCRIPT_PATH}"
    echo "## Last updated: $(date) by script version ${VERSION}"
    echo "##"
    echo "## Unmanaged block (below): your permanent custom entries."
    echo "## Managed block: StevenBlack hosts, auto-updated with your tracked edits."
    echo "##"
    echo

    echo "${UNMANAGED_BEGIN}"
    echo "#"
    echo "# This block is NOT managed by the updater."
    echo "# Any entries you put here will be preserved across automatic updates."
    echo "#"
    echo "# Add permanent overrides or dev hosts below this comment."
    echo "#"
    cat "$custom_lines"
    echo "${UNMANAGED_END}"
    echo

    managed_header
    echo
    cat "$UPSTREAM_TMP"
    echo
    echo "${MANAGED_END}"
  } > "$NEW_HOSTS_TMP"

  echo "[*] Installing new /etc/hosts…"
  mv "$NEW_HOSTS_TMP" "$ETC_HOSTS"
  chmod 644 "$ETC_HOSTS" 2>/dev/null || true

  echo "[*] Flushing DNS cache…"
  dscacheutil -flushcache 2>/dev/null || true
  killall -HUP mDNSResponder 2>/dev/null || true

  echo "[*] First run complete."
}

###############################################################################
# Decide mode: first vs subsequent
###############################################################################
extract_sections

if [ ! -f "$ORIGINAL_FILE" ]; then
  first_run
  exit 0
fi

###############################################################################
# SUBSEQUENT RUNS: compute diffs within managed section and merge
###############################################################################
echo "[*] Subsequent run: computing diffs and merging…"

# Normalize previous upstream (last stored original)
grep -v '^[[:space:]]*#' "$ORIGINAL_FILE" | sed '/^[[:space:]]*$/d' | sort -u > "$PREV_ORIGINAL_NORM"

# Normalize current managed section (may be empty or comments-only)
if [ -s "$MANAGED_TMP" ]; then
  # If MANAGED_TMP has content, still possible it's all comments/blank;
  # guard grep with || true so set -e doesn't kill us.
  grep -v '^[[:space:]]*#' "$MANAGED_TMP" | sed '/^[[:space:]]*$/d' | sort -u > "$CURRENT_MANAGED_NORM" || : > "$CURRENT_MANAGED_NORM"
else
  : > "$CURRENT_MANAGED_NORM"
fi

# PLUS: lines added locally in the managed section
# MINUS: lines removed locally in the managed section
if ! comm -13 "$PREV_ORIGINAL_NORM" "$CURRENT_MANAGED_NORM" > "$PLUS_DIFF"; then
  : > "$PLUS_DIFF"
fi
if ! comm -23 "$PREV_ORIGINAL_NORM" "$CURRENT_MANAGED_NORM" > "$MINUS_DIFF"; then
  : > "$MINUS_DIFF"
fi

# DIAGNOSTIC: Check if PLUS_DIFF has unexpected content
if [ -s "$PLUS_DIFF" ]; then
  echo "[DEBUG] PLUS_DIFF has $(wc -l < "$PLUS_DIFF") lines (should be 0 if no local changes made)"
  echo "[DEBUG] First 10 lines of PLUS_DIFF:"
  head -10 "$PLUS_DIFF" | while IFS= read -r line; do echo "  $line"; done
fi
if [ -s "$MINUS_DIFF" ]; then
  echo "[DEBUG] MINUS_DIFF has $(wc -l < "$MINUS_DIFF") lines (should be 0 if no local changes made)"
  echo "[DEBUG] First 10 lines of MINUS_DIFF:"
  head -10 "$MINUS_DIFF" | while IFS= read -r line; do echo "  $line"; done
fi

echo "[*] Local additions (managed section) saved to ${PLUS_DIFF}"
echo "[*] Local removals (managed section) saved to ${MINUS_DIFF}"

# Start from new upstream as base for managed content
cp "$UPSTREAM_TMP" "$MERGED_MANAGED_BASE"

# Apply PLUS_DIFF: append lines if not already present
echo "[*] Applying local additions to new upstream…"
if [ -s "$PLUS_DIFF" ]; then
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    if ! grep -Fxq "$line" "$MERGED_MANAGED_BASE"; then
      echo "$line" >> "$MERGED_MANAGED_BASE"
    fi
  done < "$PLUS_DIFF"
fi

# Apply MINUS_DIFF: remove those lines in a single pass
echo "[*] Applying local removals from new upstream…"
if [ -s "$MINUS_DIFF" ]; then
  tmp_filtered="${SAFE_DIR}/hosts.managed.filtered"
  # -F: fixed strings, -x: whole lines, -f: patterns from file
  grep -Fvxf "$MINUS_DIFF" "$MERGED_MANAGED_BASE" > "$tmp_filtered" || cp "$MERGED_MANAGED_BASE" "$tmp_filtered"
  mv "$tmp_filtered" "$MERGED_MANAGED_BASE"
fi

# Build final /etc/hosts: unmanaged + managed (with docs), into temp file
echo "[*] Assembling final merged /etc/hosts…"
NEW_HOSTS_TMP="$(mktemp /tmp/hosts.new.XXXXXX)"

{
  echo "##"
  echo "## /etc/hosts is partially managed by:"
  echo "##   ${SCRIPT_PATH}"
  echo "## Last updated: $(date) by script version ${VERSION}"
  echo "##"
  echo "## Unmanaged block (below): your permanent custom entries."
  echo "## Managed block: StevenBlack hosts, auto-updated with your tracked edits."
  echo "##"
  echo

  echo "${UNMANAGED_BEGIN}"
  echo "#"
  echo "# This block is NOT managed by the updater."
  echo "# Any entries you put here will be preserved across automatic updates."
  echo "#"
  cat "$UNMANAGED_TMP"
  echo "${UNMANAGED_END}"
  echo

  managed_header
  echo
  cat "$MERGED_MANAGED_BASE"
  echo
  echo "${MANAGED_END}"
} > "$NEW_HOSTS_TMP"

# Backup current /etc/hosts and install
if [ -f "$ETC_HOSTS" ]; then
  echo "[*] Backing up current /etc/hosts to ${BACKUP_FILE}"
  cp "$ETC_HOSTS" "$BACKUP_FILE"
fi

echo "[*] Installing merged /etc/hosts…"
mv "$NEW_HOSTS_TMP" "$ETC_HOSTS"
chmod 644 "$ETC_HOSTS" 2>/dev/null || true

# Update stored upstream original for next run
echo "[*] Updating stored upstream original for next run…"
cp "$UPSTREAM_TMP" "$ORIGINAL_FILE"
chmod 644 "$ORIGINAL_FILE" 2>/dev/null || true

echo "[*] Flushing DNS cache…"
dscacheutil -flushcache 2>/dev/null || true
killall -HUP mDNSResponder 2>/dev/null || true

echo "[*] Update complete."
