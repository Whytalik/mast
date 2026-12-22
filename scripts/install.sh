#!/bin/bash
# Installs Mast for all users of this Mac: app, blocking daemon, autostart.
# Usage: ./scripts/install.sh  (asks for the administrator password itself)
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ "$EUID" -eq 0 ] || exec sudo bash "$0" "$@"
[ -d "$ROOT/build/Mast.app" ] || { echo "Run ./scripts/build.sh first"; exit 1; }
SUP="/Library/Application Support/Mast"
AGENT=/Library/LaunchAgents/app.mast.agent.plist
DAEMON=/Library/LaunchDaemons/app.mast.blockd.plist
USERS=$(ps -axo uid,comm | awk '/loginwindow/ {print $1}' | sort -u)

# 1. blocking daemon (root)
mkdir -p "$SUP"
cp "$ROOT/build/blockd" "$SUP/blockd"
cp "$ROOT/Resources/adult.txt" "$ROOT/Resources/adult-popular.txt" "$SUP/"
cp "$ROOT/scripts/uninstall.sh" "$SUP/uninstall.sh"   # stays when the Homebrew package is removed first
[ -f "$SUP/blocks.json" ] || cp "$ROOT/Resources/blocks.default.json" "$SUP/blocks.json"
chown -R root:wheel "$SUP"
chmod 755 "$SUP" "$SUP/blockd" "$SUP/uninstall.sh"; chmod 644 "$SUP/blocks.json" "$SUP/adult.txt" "$SUP/adult-popular.txt"
cat > "$DAEMON" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>app.mast.blockd</string>
<key>ProgramArguments</key><array><string>$SUP/blockd</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>ThrottleInterval</key><integer>5</integer>
</dict></plist>
P
chown root:wheel "$DAEMON"; chmod 644 "$DAEMON"

# 2. menu bar app
rm -rf /Applications/Mast.app
cp -R "$ROOT/build/Mast.app" /Applications/Mast.app
chown -R root:wheel /Applications/Mast.app
codesign --force -s - /Applications/Mast.app
cat > "$AGENT" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>app.mast.agent</string>
<key>ProgramArguments</key><array><string>/Applications/Mast.app/Contents/MacOS/mast</string><string>--background</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>ProcessType</key><string>Interactive</string>
<key>LimitLoadToSessionType</key><string>Aqua</string>
<key>StandardOutPath</key><string>/dev/null</string>
</dict></plist>
P
chown root:wheel "$AGENT"; chmod 644 "$AGENT"

# 3. Firefox with DNS-over-HTTPS ignores /etc/hosts
# (set even without Firefox, so that installing it later does not open a way around)
defaults write /Library/Preferences/org.mozilla.firefox EnterprisePoliciesEnabled -bool TRUE || true
defaults write /Library/Preferences/org.mozilla.firefox DNSOverHTTPS -dict Enabled -bool false Locked -bool true || true

# 4. start
# bootout is asynchronous and bootstrap right after it fails, so retry a few times
load() { for i in 1 2 3 4 5 6 7 8 9 10; do launchctl bootstrap "$1" "$2" 2>/dev/null && return 0; sleep 1; done
         echo "Failed to start: $1 $2"; return 1; }
launchctl bootout system/app.mast.blockd 2>/dev/null || true
load system "$DAEMON"
for uid in $USERS; do
  launchctl bootout gui/$uid/app.mast.agent 2>/dev/null || true
  load gui/$uid "$AGENT" || true
done
echo "Done. Look for the Mast icon in the menu bar."
