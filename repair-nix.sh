#!/bin/sh
# Repair Nix after a macOS upgrade resets /etc. Run with: sudo ./repair-nix.sh
# Works for both the official and Determinate installers. The zsh hook lives in
# dotfiles/.zshrc.d/nix.zsh, so /etc/zshrc is left alone.
set -eu

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo" >&2; exit 1; }

KEYCHAIN=/Library/Keychains/System.keychain
UUID=$(diskutil info "Nix Store" 2>/dev/null | awk -F': *' '/Volume UUID/ {print $2}')
[ -n "$UUID" ] || { echo "No 'Nix Store' volume found; reinstall Nix" >&2; exit 1; }

# /nix mount point
grep -qx 'nix' /etc/synthetic.conf 2>/dev/null || echo 'nix' >> /etc/synthetic.conf
[ -d /nix ] || /System/Library/Filesystems/apfs.fs/Contents/Resources/apfs.util -t || true
[ -d /nix ] || { echo "/nix still missing; reboot and re-run" >&2; exit 1; }

# Mount the volume at /nix instead of /Volumes
grep -q "$UUID" /etc/fstab 2>/dev/null || \
  echo "UUID=$UUID /nix apfs rw,noauto,nobrowse,suid,owners" >> /etc/fstab

if ! mount | grep -q ' on /nix '; then
  diskutil unmount "$UUID" >/dev/null 2>&1 || true
  if diskutil info "$UUID" | grep -q 'Locked: *Yes'; then
    security find-generic-password -s "$UUID" -w "$KEYCHAIN" |
      diskutil apfs unlockVolume "$UUID" -mountpoint /nix -stdinpassphrase
  else
    diskutil mount -mountPoint /nix "$UUID"
  fi
fi

# Determinate Nix repairs its own daemons and hooks
if [ -x /nix/nix-installer ]; then
  exec /nix/nix-installer repair
fi

# Official installer: unlock/mount at boot, then restart the daemon
STORE_PLIST=/Library/LaunchDaemons/org.nixos.darwin-store.plist
if [ ! -f "$STORE_PLIST" ] && diskutil info "$UUID" | grep -q 'FileVault: *Yes'; then
  cat > "$STORE_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>org.nixos.darwin-store</string>
  <key>RunAtLoad</key>
  <true/>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/sh</string>
    <string>-c</string>
    <string>/usr/bin/security find-generic-password -s "$UUID" -w "$KEYCHAIN" | /usr/sbin/diskutil apfs unlockVolume "$UUID" -mountpoint /nix -stdinpassphrase</string>
  </array>
  <key>StandardErrorPath</key>
  <string>/var/log/nix-darwin-store.log</string>
  <key>StandardOutPath</key>
  <string>/dev/null</string>
</dict>
</plist>
EOF
  chown root:wheel "$STORE_PLIST"
  chmod 644 "$STORE_PLIST"
fi

DAEMON_PLIST=/Library/LaunchDaemons/org.nixos.nix-daemon.plist
launchctl bootout system "$DAEMON_PLIST" 2>/dev/null || true
launchctl bootstrap system "$DAEMON_PLIST"
echo "Nix repaired. Open a new terminal and run: nix --version"
