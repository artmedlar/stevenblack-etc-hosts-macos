#!/usr/bin/env bash
set -euo pipefail

# Installation script for StevenBlack Hosts Updater
# This script installs the updater script and LaunchDaemon to automatically
# update /etc/hosts with the StevenBlack hosts list.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_SCRIPT="/usr/local/bin/update-stevenblack-hosts.sh"
INSTALL_PLIST="/Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist"

echo "===================================================================="
echo "StevenBlack Hosts Updater - Installation Script"
echo "===================================================================="
echo

# Check if running as root
if [ "$(id -u)" -ne 0 ]; then
  echo "ERROR: This script must be run with sudo"
  echo "Usage: sudo ./install.sh"
  exit 1
fi

# Create /usr/local/bin if it doesn't exist
echo "[*] Ensuring /usr/local/bin exists..."
mkdir -p /usr/local/bin

# Install the updater script
echo "[*] Installing update script to ${INSTALL_SCRIPT}..."
cp "${SCRIPT_DIR}/update-stevenblack-hosts.sh" "$INSTALL_SCRIPT"
chmod 755 "$INSTALL_SCRIPT"
chown root:wheel "$INSTALL_SCRIPT"

# Install the LaunchDaemon plist
echo "[*] Installing LaunchDaemon to ${INSTALL_PLIST}..."
cp "${SCRIPT_DIR}/com.local.update-stevenblack-hosts.plist" "$INSTALL_PLIST"
chmod 644 "$INSTALL_PLIST"
chown root:wheel "$INSTALL_PLIST"

# Load the LaunchDaemon
echo "[*] Loading LaunchDaemon..."
launchctl unload "$INSTALL_PLIST" 2>/dev/null || true
launchctl load "$INSTALL_PLIST"

echo
echo "===================================================================="
echo "Installation complete!"
echo "===================================================================="
echo
echo "The updater has been installed and will run automatically:"
echo "  - Daily at 3:15 AM"
echo "  - Immediately on boot"
echo
echo "Logs are stored at:"
echo "  - /var/log/update-stevenblack-hosts.log (stdout)"
echo "  - /var/log/update-stevenblack-hosts.err (stderr)"
echo
echo "To run the update manually:"
echo "  sudo ${INSTALL_SCRIPT}"
echo
echo "To uninstall, run:"
echo "  sudo ./uninstall.sh"
echo

