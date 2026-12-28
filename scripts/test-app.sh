#!/bin/bash
# Checks of the real app: a copy of it is driven with clicks against a daemon in a temporary folder.
# Needs a logged-in desktop. For about 2 minutes windows and break screens come and go; a few seconds cover the whole screen.
# Pictures of what was on screen: build/live/.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; W="$ROOT/.build/live"; T="$(mktemp -d)"; T="$(cd "$T" && pwd -P)"
trap 'kill -9 $(cat "$T"/*/pid 2>/dev/null) 2>/dev/null; pkill -9 -f "$T/Demo.app" ; rm -rf "$T"' EXIT

locked() { swift -e 'import CoreGraphics; print((CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] != nil)' 2>/dev/null | grep -q true; }
if locked; then echo "The screen is locked, so nothing can be clicked or brought to the front. Unlock it and run again."; exit 2; fi

mkdir -p "$W"; rm -rf "$W/Sources" "$W/Tests"; cp -R "$ROOT/Sources" "$ROOT/Tests" "$ROOT/Package.swift" "$W/"
cp "$ROOT/Tests/Live/Driver.swift" "$W/Sources/MastApp/"
python3 - "$W/Sources/MastApp/main.swift" <<'P' || exit 1
import sys
p=sys.argv[1]; s=open(p).read(); a='    withExtendedLifetime(delegate)'; assert a in s
open(p,'w').write(s.replace(a,'    if let s = ProcessInfo.processInfo.environment["SCENARIO"] { DispatchQueue.main.async { drive(delegate, s) } }\n'+a))
P
(cd "$W" && swift build -c release --disable-sandbox 2>&1 | grep -E 'error|Compiling|Build' | tail -5)
BIN="$W/.build/release"; [ -x "$BIN/MastApp" ] || exit 1

mkdir -p "$T/Demo.app/Contents/MacOS"
cat > "$T/demo.swift" <<'S'
import AppKit
final class D: NSObject, NSApplicationDelegate {
    var w: NSWindow!, n = 0
    let t = NSTextView(frame: NSRect(x: 0, y: 0, width: 260, height: 60))
    func applicationDidFinishLaunching(_ x: Notification) {
        w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 260, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
        w.contentView = t; t.string = "unsaved text"; w.orderFront(nil)
        if CommandLine.arguments.last == "full" { w.styleMask.insert(.resizable); w.collectionBehavior = .fullScreenPrimary; w.toggleFullScreen(nil) }
        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in self.n += 1; try? "\(self.n) \(self.t.string)".write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8) }
    }
}
let d = D(); NSApplication.shared.delegate = d; NSApp.setActivationPolicy(.regular); NSApp.run()
S
swiftc "$T/demo.swift" -o "$T/Demo.app/Contents/MacOS/Demo" || exit 1
echo '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.mast.Live</string><key>CFBundleName</key><string>Demo</string><key>CFBundleExecutable</key><string>Demo</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' > "$T/Demo.app/Contents/Info.plist"
codesign --force -s - "$T/Demo.app" 2>/dev/null

scenario() { S="$T/$1"; mkdir -p "$S/pol"; cp "$ROOT/Resources/adult.txt" "$S/"; printf '127.0.0.1 localhost\n' > "$S/hosts"
  python3 -c "
import json,sys
c=json.load(open(sys.argv[1])); c['setupDone']=True; c['free']=[]; c['night']['apps']=[]
json.dump(c,open(sys.argv[2],'w'))" "$ROOT/Resources/blocks.default.json" "$S/blocks.json"
  "$BIN/MastDaemon" --dir "$S" --hosts "$S/hosts" --request "$S/mast-request.json" --result "$S/mast-result.json" --policy-dir "$S/pol" --grace 8 >/dev/null 2>&1 & echo $! >> "$S/pid"
  SCENARIO=$1 DEMO="$T/Demo.app" "$BIN/MastApp" --sandbox "$S" -tab Overview > "$S/out" 2>&1 & P=$!; echo $P >> "$S/pid"
  (sleep 200; kill $P) >/dev/null 2>&1 & echo $! >> "$S/pid"
  wait $P 2>/dev/null; }
ALL="${*:-window apps access full}"; J=""
case " $ALL " in *" full "*) scenario full ;; esac   # first and alone: it takes the whole screen from the others
for s in $ALL; do [ "$s" = full ] || { scenario "$s" & J="$J $!"; }; done; [ -z "$J" ] || wait $J

grep -hE '^(ok|FAIL)' "$T"/*/out
rm -rf "$ROOT/build/live"; mkdir -p "$ROOT/build/live"; cp "$T"/*/shots/*.png "$ROOT/build/live/" 2>/dev/null
for s in $ALL; do cp "$T/$s/out" "$ROOT/build/live/$s.log"; done
locked && echo "The screen was locked during the run: failures may come from that."
N=$(cat "$T"/*/out | grep -c '^ok'); W=0; for s in $ALL; do case $s in window) W=$((W+25)) ;; apps) W=$((W+18)) ;; access) W=$((W+6)) ;; full) W=$((W+2)) ;; esac; done
echo "$N of $W passed"; [ "$N" -eq "$W" ]
