# StevenBlack Hosts Updater for macOS

Automatically updates `/etc/hosts` with the [StevenBlack hosts list](https://github.com/StevenBlack/hosts) to block ads, malware, and tracking domains.

## Features

- **Automatic daily updates** via macOS LaunchDaemon
- **Preserves custom entries** in an unmanaged section
- **Tracks local modifications** to the managed section and merges them forward
- **Automatic backups** before each update
- **DNS cache flushing** after updates

## Hosts File Variants

By default, this script downloads the **Unified hosts** (adware + malware) variant with **84,188 domains**.

StevenBlack maintains [31 different variants](https://github.com/StevenBlack/hosts/blob/master/readme.md) with additional blocking categories:

- **Unified hosts + fakenews** - Blocks fake news sites
- **Unified hosts + gambling** - Blocks gambling sites  
- **Unified hosts + porn** - Blocks adult content
- **Unified hosts + social** - Blocks social media sites
- Various combinations of the above

**To use a different variant:** Edit `update-stevenblack-hosts.sh` and change the `URL` variable (line 20) to point to your preferred variant. See the [StevenBlack hosts README](https://github.com/StevenBlack/hosts/blob/master/readme.md) for the full list of available URLs.

For example, to block ads + malware + social media:
```bash
URL="https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/social/hosts"
```

## How It Works

The script divides `/etc/hosts` into two sections:

1. **UNMANAGED section** - Your custom host entries that are never touched
2. **MANAGED section** - StevenBlack hosts list, auto-updated daily

If you modify entries in the managed section (add/remove lines), those changes are tracked and merged forward on the next update.

## Installation

```bash
cd ~/local/stevenblack-etc-hosts-macos
sudo ./install.sh
```

This will:
- Install the update script to `/usr/local/bin/update-stevenblack-hosts.sh`
- Install the LaunchDaemon to run updates daily at 3:15 AM
- Run the initial update

## Manual Update

To run an update manually:

```bash
sudo /usr/local/bin/update-stevenblack-hosts.sh
```

## Adding Custom Host Entries

To add permanent custom entries that won't be removed by updates:

1. Open `/etc/hosts` (requires sudo)
2. Add your entries between these markers:
   ```
   # ==== LOCAL UNMANAGED HOSTS (PERSISTED ACROSS UPDATES) - BEGIN ====
   
   # Add your custom entries here
   
   # ==== LOCAL UNMANAGED HOSTS (PERSISTED ACROSS UPDATES) - END ====
   ```

Example:
```
# ==== LOCAL UNMANAGED HOSTS (PERSISTED ACROSS UPDATES) - BEGIN ====
#
# This block is NOT managed by the updater.
# Any entries you put here will be preserved across automatic updates.
#
127.0.0.1   myapp.local
127.0.0.1   dev.example.com
# ==== LOCAL UNMANAGED HOSTS (PERSISTED ACROSS UPDATES) - END ====
```

## Logs

Logs are stored at:
- `/var/log/update-stevenblack-hosts.log` (stdout)
- `/var/log/update-stevenblack-hosts.err` (stderr)

To view recent logs:
```bash
tail -f /var/log/update-stevenblack-hosts.log
```

## State Directory

The script stores state in `/usr/local/stevenblack-hosts/`:
- `hosts.original` - Last upstream version for diff tracking
- `hosts.backup.*` - Timestamped backups of `/etc/hosts`
- Various temporary files for diff computation

## Changing the Update Schedule

The default schedule is daily at 3:15 AM. To change this:

1. Edit `/Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist`
2. Modify the `StartCalendarInterval` section
3. Reload the daemon:
   ```bash
   sudo launchctl unload /Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist
   sudo launchctl load /Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist
   ```

## Disabling Automatic Updates

To disable the automatic updates:

```bash
sudo launchctl unload /Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist
```

To re-enable:

```bash
sudo launchctl load /Library/LaunchDaemons/com.local.update-stevenblack-hosts.plist
```

## Uninstallation

```bash
cd ~/local/stevenblack-etc-hosts-macos
sudo ./uninstall.sh
```

This removes the script and LaunchDaemon. It will ask if you want to remove the state directory (which contains backups).

**Note:** Uninstalling does not modify `/etc/hosts`. The managed content will remain until you manually edit it.

## Troubleshooting

### Check if the LaunchDaemon is loaded

```bash
sudo launchctl list | grep stevenblack
```

### Check recent update status

```bash
tail -50 /var/log/update-stevenblack-hosts.log
```

### Force an immediate update

```bash
sudo /usr/local/bin/update-stevenblack-hosts.sh
```

### View current /etc/hosts metadata

The top of `/etc/hosts` shows:
- Which script manages it
- When it was last updated
- Which script version was used

## Technical Details

### First Run

On first run (when `/usr/local/stevenblack-hosts/hosts.original` doesn't exist):
1. Downloads the latest StevenBlack hosts list
2. Compares existing `/etc/hosts` with the upstream list
3. Keeps any custom entries not in the upstream list in the UNMANAGED section
4. Installs the full upstream list in the MANAGED section

### Subsequent Runs

1. Downloads the latest StevenBlack hosts list
2. Computes diff between previous upstream and current managed section
3. Identifies local additions and removals
4. Applies those changes to the new upstream version
5. Rebuilds `/etc/hosts` with preserved unmanaged entries

### Performance

The script uses efficient `comm` and `grep` operations. Updates typically complete in 1-2 seconds even with 80,000+ host entries.

## Credits

- [StevenBlack/hosts](https://github.com/StevenBlack/hosts) - The upstream hosts list
- This script and automation by Art

## License

MIT License - Feel free to modify and distribute.

