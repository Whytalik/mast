#!/bin/bash
# End-to-end checks of the daemon on temporary files; nothing real is touched. Run ./scripts/build.sh first.
# Scenarios are independent and run at the same time.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; D="$ROOT/build/blockd"
T="$(mktemp -d)"; T="$(cd "$T" && pwd -P)"
trap 'kill -9 $(cat "$T"/*/pid 2>/dev/null) 2>/dev/null; rm -rf "$T"' EXIT
printf 'import Foundation\nsleep(120)\n' > "$T/f.swift"; swiftc "$T/f.swift" -o "$T/fake" || exit 1

new() { S="$T/$1"; mkdir -p "$S/d" "$S/pol"; cd "$S" || exit 1; printf '127.0.0.1 localhost\n' > hosts; cp hosts hosts0
        cp "$ROOT/Resources/adult.txt" "$ROOT/Resources/adult-popular.txt" d/; python3 -c "
import json,sys
c=json.load(open(sys.argv[1])); c['setupDone']=c['adult']=True; c['adultSites']=['own.example']
for g in c['groups']: g['enabled']=True
json.dump(c,open('d/blocks.json','w'))" "$ROOT/Resources/blocks.default.json"
        A=(--dir "$S/d" --hosts "$S/hosts" --request "$S/req" --result "$S/res" --policy-dir "$S/pol" --grace 4); }
ok() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1"; fi; }
# night on|off, app id. Each scenario needs its own id: the daemon closes apps anywhere on the Mac.
night() { python3 - "$1" "$2" <<'P'
import json,sys
c=json.load(open('d/blocks.json'))
c['night']={'enabled':sys.argv[1]=='1','from':'00:00','to':'23:59','apps':[{'id':sys.argv[2],'name':'F'},{'id':'app.mast.Mast','name':'M'}]}
json.dump(c,open('d/blocks.json.new','w'))
P
}
ask() { python3 -c "import json,sys;json.dump(json.loads(sys.argv[1]),open('req.tmp','w'))" "$1"; mv req.tmp req; for _ in $(seq 40); do [ -e req ] || break; sleep 0.1; done; sleep 0.3; }
bundle() { mkdir -p "$1/Contents/MacOS"; cp "$T/fake" "$1/Contents/MacOS/fake"
  echo "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>$2</string></dict></plist>" > "$1/Contents/Info.plist"; }
start() { "$D" "${A[@]}" >/dev/null 2>&1 & echo $! >> pid; }
run() { "$1/Contents/MacOS/fake" & P=$!; echo $P >> pid; }
alive() { kill -0 "$1" 2>/dev/null; }
state() { ps -o stat= -p "$1" 2>/dev/null | cut -c1; }
asleep() { [ "$(state "$1")" = T ]; }
awake() { alive "$1" && ! asleep "$1"; }

fresh() { new fresh; cp "$ROOT/Resources/blocks.default.json" d/blocks.json; "$D" --once "${A[@]}" >/dev/null 2>&1
  ok "fresh install: nothing blocked" 'cmp -s hosts hosts0'
  "$D" --once --dir "$S/d" --hosts "$S/hosts" --request "$S/req" --result "$S/res" >/dev/null 2>&1; R=$?; ok "trial run without all paths refused" '[ $R -eq 64 ]'; }
hosts() { new hosts; "$D" --once "${A[@]}" >/dev/null 2>&1
  ok "hosts: sites blocked" 'grep -q "^0.0.0.0 instagram.com" hosts'
  ok "hosts: Private Relay off" 'grep -q "^0.0.0.0 mask.icloud.com" hosts'
  pol() { plutil -extract "$2" json -o - "pol/$1.plist" 2>/dev/null; }
  ok "hosts: own adult site blocked" 'grep -q "^0.0.0.0 www.own.example" hosts && pol com.google.Chrome URLBlocklist | grep -q "\"own.example\""'
  ok "browsers: 6 policies" '[ $(grep -l DnsOverHttpsMode pol/*.plist | wc -l) -eq 6 ]'
  ok "browsers: sites closed at all hours" 'pol com.google.Chrome URLBlocklist | grep -q "\"instagram.com\"" && pol com.google.Chrome URLBlocklist | grep -q "\"pornhub.com\""'
  ok "browsers: no sites with open hours" '! pol com.google.Chrome URLBlocklist | grep -q "\"youtube.com\""'
  MINE="pol/$(id -un)/com.google.Chrome.plist"; ok "browsers: told at once through the file of the login name" '[ -e "$MINE" ] && [ -e pol/root/com.google.Chrome.plist ]'; touch -t 202001010000 "$MINE"
  ok "Firefox: adult sites" 'pol org.mozilla.firefox WebsiteFilter | grep -q "pornhub.com"'
  plutil -insert URLBlocklist.0 -string admin.example pol/com.google.Chrome.plist; python3 -c "
import json; c=json.load(open('d/blocks.json')); c['adult']=False; [g.update(enabled=False) for g in c['groups']]; json.dump(c,open('d/blocks.json','w'))"
  cp d/blocks.json open.json; "$D" --once "${A[@]}" >/dev/null 2>&1; ok "browsers: only our sites are taken out" '[ "$(pol com.google.Chrome URLBlocklist)" = "[\"admin.example\"]" ]'
  ok "browsers: told again after a change" '[ -n "$(find "$MINE" -newermt 2025-01-01)" ]'
  python3 -c "
import json; c=json.load(open('d/blocks.json')); c['adult']=True; [g.update(enabled=True) for g in c['groups']]; json.dump(c,open('d/blocks.json','w'))"
  plutil -remove URLBlocklist pol/com.google.Chrome.plist
  printf '# caf\351\n' >> hosts0; cp hosts0 hosts; "$D" --once "${A[@]}" >/dev/null 2>&1; ok "hosts: bytes that are not UTF-8 survive" 'grep -q instagram hosts && head -c 24 hosts | cmp -s - <(head -c 24 hosts0)'
  "$D" --remove "${A[@]}" >/dev/null 2>&1
  ok "remove: hosts as before" 'cmp -s hosts hosts0'; ok "remove: no policies left" '[ -z "$(ls pol | grep -v firefox)" ] && ! pol org.mozilla.firefox WebsiteFilter >/dev/null'; }
pin() { new pin; start; sleep 1; ask '{"id":"1","op":"setPin","new":"1234"}'; ok "pin: set" 'grep -q "\"ok\" : true" res'
  ok "pin: file is private" '[ "$(stat -f %Lp d/pin.json)" = 600 ]'
  for i in 1 2 3 4 5; do ask '{"id":"x'$i'","op":"check","pin":"0000"}'; done
  ask '{"id":"2","op":"check","pin":"1234"}'; ok "pin: locked after 5 mistakes" 'grep -q "Too many" res'; }
junk() { new junk; start; sleep 1; mkfifo req; sleep 2.2; ok "request: pipe does not hang the daemon" '[ ! -e req ]'
  mkdir -p req/deep; sleep 2.2; ok "request: folder moved aside, not deleted" 'ls -d req.junk-*/deep >/dev/null 2>&1'
  ln -s "$S/d/blocks.json" req; sleep 2.2; ok "request: link ignored, target kept" '[ ! -L req ] && [ -s d/blocks.json ]'
  ask '{"id":"9","op":"check"}'; ok "request: works afterwards" 'grep -q "\"id\" : \"9\"" res'; }
nightboot() { new nightboot; night 1 test.mast.Boot; mv d/blocks.json.new d/blocks.json; bundle Plain.app test.mast.Boot; bundle Outer.app/Inner.app test.mast.Boot; bundle Other.app test.mast.other
  run Plain.app; P1=$P; run Outer.app/Inner.app; P2=$P; run Other.app; P3=$P; start; W=$!; sleep 5.5
  ok "night: open app asleep, not closed" 'asleep $P1'; ok "night: app inside another bundle asleep" 'asleep $P2'; ok "night: other app left alone" 'awake $P3'
  bundle Other.app test.mast.Boot; sleep 5; ok "night: changed Info.plist noticed" 'asleep $P3'
  kill -CONT $P1; sleep 1.7; ok "night: woken by hand, asleep again" 'asleep $P1'
  kill -9 $W; sleep 0.3; night 0 test.mast.Boot; mv d/blocks.json.new d/blocks.json; start; W=$!; sleep 1.8; ok "daemon killed: the next one wakes the apps" 'awake $P1 && awake $P2'
  night 1 test.mast.Boot; mv d/blocks.json.new d/blocks.json; sleep 9; asleep $P1; A1=$?; kill $W; sleep 1.8; ok "daemon stopped: nothing stays asleep" '[ $A1 -eq 0 ] && awake $P1'; }
nightlate() { new nightlate; bundle Plain.app test.mast.Late; run Plain.app; start; sleep 1.5; ok "night off: app runs" 'awake $P'
  night 1 test.mast.Late; ask "{\"id\":\"1\",\"op\":\"apply\",\"config\":$(cat d/blocks.json.new)}"; ok "night: Mast itself cannot be listed" '! grep -q app.mast d/blocks.json'
  sleep 1; ok "night enabled late: grace first" 'awake $P'; sleep 9; ok "night enabled late: then asleep" 'asleep $P'
  ask '{"id":"2","op":"leaving"}'; sleep 1.3; ok "shutdown: apps wake to answer" 'awake $P'; }

group() { new group; bundle Plain.app test.mast.Group; run Plain.app; start; sleep 1.5; ok "group: app outside groups runs" 'awake $P'
  set_group() { python3 -c "
import json,sys; c=json.load(open('d/blocks.json')); c['groups'][0].update(apps=[{'id':'test.mast.group','name':'G'}],allow=[],enabled=sys.argv[1]=='1'); json.dump(c,open('new','w'))" "$1"
    ask "{\"id\":\"$1$RANDOM\",\"op\":\"apply\",\"config\":$(cat new)}"; }
  set_group 1; sleep 1; ok "group: grace when it closes" 'awake $P'
  sleep 9; ok "group: then app asleep" 'asleep $P'; set_group 0; sleep 1.5; ok "group: open again, app awake" 'awake $P'
  kill -9 $P; set_group 1; sleep 6; run Plain.app; sleep 2.5; ok "group: app opened while closed is refused" '! alive $P'; }

guard() { new guard; start; sleep 1; ask '{"id":"1","op":"setPin","new":"1234","guarded":true}'; ask '{"id":"2","op":"forgot"}'
  ok "guarded pin: waiting does not reset it" 'grep -q "Only an administrator" res && ! grep -q resetAt d/pin.json'
  ask '{"id":"3","op":"guardPin","pin":"0000","value":false}'; ok "guarded pin: cannot be loosened without it" 'grep -q "Wrong PIN" res && grep -q "\"guarded\" : true" d/pin.json'
  "$D" --reset-pin "${A[@]}"; ask '{"id":"4","op":"check"}'; ok "guarded pin: administrator resets it" '[ ! -e d/pin.json ] && grep -q "\"ok\" : true" res'
  cp d/blocks.json good; printf '{"free": [' > d/blocks.json; "$D" --once "${A[@]}" >/dev/null 2>&1; ok "damaged settings: last good ones come back" 'cmp -s good d/blocks.json'; }

off() { new off; bundle Plain.app test.mast.Off; run Plain.app; night 1 test.mast.Off; mv d/blocks.json.new d/blocks.json; A+=(--off-time 14); start; W=$!; sleep 6
  asleep $P; A1=$?; ask '{"id":"1","op":"setPin","new":"1234"}'; ask '{"id":"2","op":"disable","pin":"0000"}'
  ok "off: needs the PIN" '[ $A1 -eq 0 ] && grep -q "Wrong PIN" res && grep -q "0.0.0.0 instagram.com" hosts'
  python3 - <<'P'
import json,os,time
with open('req.tmp','w') as f: f.write('{"id":"3","op":"disable","pin":"1234"}')
t=time.time(); os.rename('req.tmp','req')
while time.time()-t<5 and json.load(open('res')).get('id')!='3': time.sleep(.01)
q=time.time()-t<0.8 and 'offUntil' in json.load(open('d/night.json'))
open('quick','w').write('yes' if q else 'no')
P
  ok "off: answered at once, already published" 'grep -q yes quick'
  sleep 1.5; U=$(cat d/off.json)
  ok "off: sites open" 'cmp -s hosts hosts0 && ! grep -q URLBlocklist pol/com.google.Chrome.plist'; ok "off: app awake, also at night" 'awake $P'
  ask '{"id":"4","op":"disable","pin":"1234"}'; ok "off: cannot be made longer" 'grep -q "off already" res && [ "$U" = "$(cat d/off.json)" ]'
  kill $W; sleep 1.2; start; sleep 1.5; ok "off: survives a restart" 'awake $P && cmp -s hosts hosts0'
  sleep 11; ok "off: sites close again, app gets its grace" 'grep -q "0.0.0.0 instagram.com" hosts && awake $P'
  sleep 8; ok "off: then asleep" 'asleep $P'; ask '{"id":"5","op":"disable","pin":"1234"}'; sleep 1.5; ok "off: works again afterwards" 'grep -q "\"ok\" : true" res && awake $P'; }

pub() { python3 -c "import json,sys;n=json.load(open('d/night.json'));print(*(n.get(k) for k in sys.argv[1:]))" "$@"; }
early() { new early; bundle Early.app test.mast.Early; run Early.app; night 1 test.mast.Early; mv d/blocks.json.new d/blocks.json; start; sleep 1
  ask '{"id":"1","op":"setPin","new":"1234"}'; ask '{"id":"2","op":"disable","pin":"1234"}'; sleep 6
  ok "pauses: open, two left" 'cmp -s hosts hosts0 && awake $P && [ "$(pub unblocksLeft unblockLimit)" = "2 3" ]'
  ask '{"id":"3","op":"enable"}'; sleep 0.7; ok "pauses: blocked again without the PIN, app gets its grace" 'grep -q "0.0.0.0 instagram.com" hosts && awake $P && [ "$(pub offUntil unblocksLeft)" = "None 2" ]'
  sleep 8; ok "pauses: then asleep, also at night" 'asleep $P'; }
# totp <secret> <steps from now>: what an authenticator app would show
totp() { python3 -c "
import sys,time,hmac,base64,struct
m=hmac.new(base64.b32decode(sys.argv[1]),struct.pack('>Q',int(time.time())//30+int(sys.argv[2])),'sha1').digest(); o=m[19]&15
print('%06d'%((struct.unpack('>I',m[o:o+4])[0]&0x7fffffff)%1000000))" "$1" "$2"; }
phone() { new phone; K=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ; start; W=$!; sleep 1; ask '{"id":"1","op":"setPin","new":"1234"}'; ask '{"id":"2","op":"forgot"}'
  [ $(($(date +%s) % 30)) -lt 20 ] || sleep $((31 - $(date +%s) % 30))   # not across the end of a code
  C=$(totp $K 0); ask "{\"id\":\"3\",\"op\":\"pairPhone\",\"pin\":\"0000\",\"secret\":\"$K\",\"code\":\"$C\"}"; ok "phone: pairing needs the PIN" 'grep -q "Wrong PIN" res && ! grep -q phone\" d/pin.json'
  ask "{\"id\":\"4\",\"op\":\"pairPhone\",\"pin\":\"1234\",\"secret\":\"$K\",\"code\":\"$(totp $K 9)\"}"; ok "phone: pairing needs a right code" 'grep -q "Wrong code" res && ! grep -q "$K" d/pin.json'
  ask "{\"id\":\"5\",\"op\":\"pairPhone\",\"pin\":\"1234\",\"secret\":\"$K\",\"code\":\"$C\"}"; ok "phone: paired, the reset that ran is off" 'grep -q "\"ok\" : true" res && grep -q "\"phone\" : true" d/status.json && ! grep -q resetAt d/pin.json'
  ok "phone: its key is in no public file" '! grep -q "$K" res d/status.json d/night.json && [ "$(stat -f %Lp d/pin.json)" = 600 ]'
  ask '{"id":"6","op":"forgot"}'; ok "phone: waiting does not reset the PIN" 'grep -q "paired phone" res && ! grep -q resetAt d/pin.json'
  ask "{\"id\":\"7\",\"op\":\"phoneCode\",\"code\":\"$C\"}"; ok "phone: a code works once" 'grep -q "Wrong code" res'
  ask "{\"id\":\"8\",\"op\":\"phoneReset\",\"code\":\"$C\",\"new\":\"5678\"}"; ok "phone: no new PIN without a right code" 'grep -q expired res'
  for i in 1 2 3 4 5; do ask '{"id":"x'$i'","op":"check","pin":"0000"}'; done; N=$(totp $K 1)
  ask "{\"id\":\"9\",\"op\":\"phoneCode\",\"code\":\"$N\"}"; ok "phone: the next code, though the PIN is locked" 'grep -q "\"ok\" : true" res'
  ask '{"id":"10","op":"phoneReset","code":"000000","new":"5678"}'; ok "phone: the new PIN needs that code too" 'grep -q expired res'
  ask "{\"id\":\"11\",\"op\":\"phoneReset\",\"code\":\"$N\",\"new\":\"5678\"}"; ask '{"id":"12","op":"check","pin":"5678"}'; ok "phone: new PIN, phone still paired" 'grep -q "\"ok\" : true" res && grep -q "\"phone\" : true" d/status.json'
  sleep $((31 - $(date +%s) % 30)); N=$(totp $K 1); ask "{\"id\":\"a\",\"op\":\"phoneCode\",\"code\":\"$N\"}"; grep -q '"ok" : true' res; R=$?; ask '{"id":"b","op":"setPin","pin":"5678","new":"5678"}'
  ask "{\"id\":\"c\",\"op\":\"phoneReset\",\"code\":\"$N\",\"new\":\"9999\"}"; ok "phone: a PIN changed meanwhile stays" '[ $R -eq 0 ] && grep -q expired res'
  ask "{\"id\":\"13\",\"op\":\"phoneReset\",\"code\":\"$N\",\"new\":\"9999\"}"; ok "phone: one new PIN per code" 'grep -q expired res'
  for i in 1 2 3 4 5; do ask '{"id":"y'$i'","op":"phoneCode","code":"000000"}'; done; ask '{"id":"14","op":"phoneCode","code":"000000"}'; ok "phone: locked after 5 wrong codes" 'grep -q "Too many" res'
  ask '{"id":"15","op":"unpairPhone","pin":"0000"}'; grep -q "Wrong PIN" res; R=$?; ask '{"id":"16","op":"unpairPhone","pin":"5678"}'; ok "phone: unpaired with the PIN only" '[ $R -eq 0 ] && ! grep -q "$K" d/pin.json && grep -q "\"phone\" : false" d/status.json'; }
pauses() { new pauses; start; W=$!; sleep 1; ask '{"id":"1","op":"setPin","new":"1234"}'
  for i in 3 4 5; do ask "{\"id\":\"$i\",\"op\":\"disable\",\"pin\":\"1234\"}"; ask '{"id":"x","op":"enable"}'; done
  kill $W; sleep 1.2; start; W=$!; sleep 1.2; ask '{"id":"6","op":"disable","pin":"1234"}'; ok "pauses: a fourth is refused, also after a restart" 'grep -q "No unblocks left" res && grep -q "0.0.0.0 instagram.com" hosts'
  ask '{"id":"7","op":"setLimit","pin":"0000","value":5}'; ok "pauses: the limit needs the PIN" 'grep -q "Wrong PIN" res'
  ask '{"id":"8","op":"setLimit","pin":"1234","value":5}'; ok "pauses: a new limit waits for tomorrow" 'grep -q "\"ok\" : true" res && [ "$(pub unblockLimit nextLimit unblocksLeft)" = "3 5 0" ]'
  ask '{"id":"9","op":"setLimit","pin":"1234","value":4}'; ok "pauses: one change a day" 'grep -q "changed today" res'
  ask '{"id":"10","op":"dayOff","pin":"0000"}'; ok "pauses: a day off needs the PIN" 'grep -q "Wrong PIN" res && [ "$(pub daysOffLeft)" = 5 ]'
  ask '{"id":"11","op":"dayOff","pin":"1234"}'; sleep 0.7; ok "pauses: a day off opens everything" 'cmp -s hosts hosts0 && [ "$(pub dayOff daysOffLeft)" = "True 4" ]'
  ask '{"id":"12","op":"enable"}'; kill $W; sleep 1.2
  python3 -c "import json;p=json.load(open('d/off.json'));p['day']=p['day'][:8]+'00';p['daysOff']=5;json.dump(p,open('d/off.json','w'))"
  start; sleep 1.5; ok "pauses: the next day has the new limit" '[ "$(pub unblockLimit nextLimit unblocksLeft)" = "5 None 5" ]'
  ask '{"id":"13","op":"dayOff","pin":"1234"}'; ok "pauses: five days off a year" 'grep -q "No days off left" res'; }

for s in fresh hosts pin junk nightboot nightlate group guard off early phone pauses; do ( $s ) > "$T/$s.out" 2>/dev/null & J="$J $!"; done
wait $J; cat "$T"/*.out; ! grep -q FAIL "$T"/*.out && [ "$(grep -c '^ok' "$T"/*.out | awk -F: '{n+=$2} END {print n}')" -eq 77 ]
