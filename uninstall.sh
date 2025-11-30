#!/usr/bin/env bash
set -euo pipefail

# Uninstallation script for StevenBlack Hosts Updater

INSTALL_SCRIPT="/usr/local/bin/update-stevenblack-hosts.sh"
INSTALL_PLIST="/Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist"
STATE_DIR="/usr/local/stevenblack-hosts"

echo "===================================================================="
echo "StevenBlack Hosts Updater - Uninstallation Script"
echo "===================================================================="
echo

# Check if running as root
if [ "$(id -u)" -ne 0 ]; then
  echo "ERROR: This script must be run with sudo"
  echo "Usage: sudo ./uninstall.sh"
  exit 1
fi

# Unload the LaunchDaemon
if [ -f "$INSTALL_PLIST" ]; then
  echo "[*] Unloading LaunchDaemon..."
  launchctl unload "$INSTALL_PLIST" 2>/dev/null || true
  
  echo "[*] Removing LaunchDaemon plist..."
  rm -f "$INSTALL_PLIST"
fi

# Remove the script
if [ -f "$INSTALL_SCRIPT" ]; then
  echo "[*] Removing update script..."
  rm -f "$INSTALL_SCRIPT"
fi

# Ask about state directory
if [ -d "$STATE_DIR" ]; then
  echo
  echo "State directory found: ${STATE_DIR}"
  echo "This contains backups and tracking information."
  echo
  read -p "Remove state directory? [y/N] " -n 1 -r
  echo
  if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "[*] Removing state directory..."
    rm -rf "$STATE_DIR"
  else
    echo "[*] Keeping state directory."
  fi
fi

echo
echo "===================================================================="
echo "Uninstallation complete!"
echo "===================================================================="
echo
echo "Note: /etc/hosts has not been modified."
echo "The managed content will remain until you manually edit it."
echo

