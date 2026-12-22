#!/bin/bash
# Removes Mast completely: app, daemon, /etc/hosts section, Chrome and Firefox policies.
# Usage: ./scripts/uninstall.sh
[ "$EUID" -eq 0 ] || exec sudo bash "$0" "$@"
SUP="/Library/Application Support/Mast"
FF=/Library/Preferences/org.mozilla.firefox
for uid in $(ps -axo uid,comm | awk '/loginwindow/ {print $1}' | sort -u); do launchctl bootout gui/$uid/app.mast.agent 2>/dev/null; done
# stop the daemon first, or it would write the hosts section back
launchctl bootout system/app.mast.blockd 2>/dev/null
for i in 1 2 3 4 5 6 7 8 9 10; do launchctl print system/app.mast.blockd >/dev/null 2>&1 || break; sleep 1; done
[ -x "$SUP/blockd" ] && "$SUP/blockd" --remove
# Firefox: remove our policy, and the policy switch only if nothing else is set there
if defaults read "$FF" DNSOverHTTPS >/dev/null 2>&1; then
  defaults delete "$FF" DNSOverHTTPS
  [ "$(defaults read "$FF" 2>/dev/null | grep -c ' = ')" -le 1 ] && defaults delete "$FF" EnterprisePoliciesEnabled 2>/dev/null
fi
rm -f /Library/LaunchAgents/app.mast.agent.plist /Library/LaunchDaemons/app.mast.blockd.plist
rm -rf /Applications/Mast.app "$SUP" /Users/Shared/mast-*.json
echo "Removed."
