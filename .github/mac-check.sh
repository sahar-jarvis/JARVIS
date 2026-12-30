#!/bin/bash
# Installs JARVIS from the disk image ($DMG), checks it and starts it.
set -euo pipefail
cd w
mkdir -p m2 && hdiutil attach "$DMG" -nobrowse -noautoopen -readonly -mountpoint "$PWD/m2" >/dev/null
ls m2
ditto m2/JARVIS.app "$RUNNER_TEMP/JARVIS.app"
hdiutil detach "$PWD/m2" -quiet || true
APP="$RUNNER_TEMP/JARVIS.app"
codesign --verify --deep --strict --verbose=2 "$APP"
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist"
uname -m; sw_vers -productVersion; lipo -archs "$APP/Contents/MacOS/JARVIS" | tee archs.txt; grep -qw "$ARCH" archs.txt
"$APP/Contents/Resources/mac/bin/jarvis-stt" --check --lang he-IL
export JARVIS_USER_DATA_DIR="$RUNNER_TEMP/jarvis-profile"
"$APP/Contents/MacOS/JARVIS" --remote-debugging-port=9333 > "$RUNNER_TEMP/jarvis.out" 2>&1 &
PID=$!
started() { for i in $(seq 1 "$2"); do grep -q "started on darwin" "$1/logs/jarvis.log" 2>/dev/null && { echo "$3 started after $i s"; return 0; }; sleep 1; done; echo "$3 did not start in $2 s"; return 1; }
# It did not start: what it is waiting for, whether it starts later, and whether the version before does on this Mac.
why() {
  set +e
  cat "$RUNNER_TEMP/jarvis.out"; uptime; ps -axo pid,stat,time,comm | grep -i "jarvis\|syspolicy\|XProtect\|amfid" | grep -v grep
  sample $PID 2 -mayDie 2>/dev/null | sed -n '/Call graph/,/Total number/p' | cut -c1-170 | head -70
  ls -laR "$JARVIS_USER_DATA_DIR" | head -30
  /usr/bin/log show --last 2m --style compact --predicate 'process == "syspolicyd" OR process == "amfid" OR process == "securityd"' 2>/dev/null | grep -i jarvis | cut -c1-220 | tail -15
  started "$JARVIS_USER_DATA_DIR" 60 "the new version, waited longer,"
  kill -9 $PID; sleep 2
  JARVIS_USER_DATA_DIR="$RUNNER_TEMP/p2" "$APP/Contents/MacOS/JARVIS" >/dev/null 2>&1 & PID=$!
  started "$RUNNER_TEMP/p2" 60 "the new version, opened again,"; kill -9 $PID
  mkdir -p m0 && hdiutil attach old.dmg -nobrowse -noautoopen -readonly -mountpoint "$PWD/m0" >/dev/null && ditto m0/JARVIS.app "$RUNNER_TEMP/old/JARVIS.app"
  JARVIS_USER_DATA_DIR="$RUNNER_TEMP/p0" "$RUNNER_TEMP/old/JARVIS.app/Contents/MacOS/JARVIS" >/dev/null 2>&1 & PID=$!
  started "$RUNNER_TEMP/p0" 60 "the version before"; kill -9 $PID
  exit 1
}
started "$JARVIS_USER_DATA_DIR" 60 "JARVIS" || why
grep "started on darwin" "$JARVIS_USER_DATA_DIR/logs/jarvis.log"
test -f "$APP/Contents/Resources/mobile/phone.js"
picture() { if screencapture -x shot.png; then sips -s format jpeg -s formatOptions 45 -Z 1100 shot.png --out shot.jpg >/dev/null; echo "PICTURE $1 $(base64 < shot.jpg | tr -d '\n')"; fi; }
sleep 6; picture intro || true
cat > look.mjs <<'JS'
const wait = (ms) => new Promise((r) => setTimeout(r, ms))
const ask = async (p, expression) => {
  const ws = new WebSocket(p.webSocketDebuggerUrl)
  await new Promise((ok, no) => { ws.onopen = ok; ws.onerror = no })
  const v = await new Promise((ok) => { ws.onmessage = (m) => ok(JSON.parse(m.data).result?.result?.value); ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression } })) })
  ws.close()
  return v
}
// Reported, not required.
const hebrew = async (p) => {
  console.log('Hebrew button: ' + (await ask(p, "(() => { const b = [...document.querySelectorAll('button')].find((x) => x.textContent.trim() === 'עברית'); b?.click(); return b ? 'pressed' : 'not found' })()")))
  await wait(3000)
  console.log('after it: ' + (await ask(p, "document.documentElement.dir + ' | ' + document.body.innerText.slice(0, 300)")))
}
let last = 'no window'
for (let i = 0; i < 45; i++) {
  try {
    const pages = (await (await fetch('http://127.0.0.1:9333/json')).json()).filter((p) => p.type === 'page')
    for (const p of pages) {
      const ws = new WebSocket(p.webSocketDebuggerUrl)
      await new Promise((ok, no) => { ws.onopen = ok; ws.onerror = no })
      const text = await new Promise((ok) => {
        ws.onmessage = (m) => ok(JSON.parse(m.data).result?.result?.value ?? '')
        ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: 'document.body.innerText.slice(0, 600)' } }))
      })
      ws.close()
      last = text
      // A key skips the intro.
      if (await ask(p, "(() => { const b = !!document.querySelector('.boot'); if (b) window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true })); return b })()")) { await wait(1000); continue }
      if (text.trim().length > 40) { console.log('the window shows:\n' + text); await hebrew(p); process.exit(0) }
    }
  } catch (e) { last = String(e) }
  await wait(1000)
}
console.log('nothing on screen: ' + last); process.exit(1)
JS
node look.mjs
kill -0 $PID

# The live wallpaper: behind the desktop icons and above the Mac's own picture. Reported, not required.
cat > wall.mjs <<'JS'
const list = async () => (await (await fetch('http://127.0.0.1:9333/json')).json()).filter((p) => p.type === 'page')
const p = (await list()).find((x) => !x.url.includes('wallpaper'))
const ws = new WebSocket(p.webSocketDebuggerUrl)
await new Promise((ok) => (ws.onopen = ok))
ws.onmessage = async (m) => {
  console.log('wallpaper switched on: ' + JSON.stringify(JSON.parse(m.data).result?.result?.value))
  await new Promise((r) => setTimeout(r, 6000))
  console.log('windows: ' + (await list()).map((x) => x.url.split('/').pop()).join(', '))
  process.exit(0)
}
ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { awaitPromise: true, returnByValue: true, expression: "window.jarvis.settings.update({ ui: { liveWallpaper: true } }).then(() => window.jarvis.app.minimize()).then(() => 'yes', (e) => String(e))" } }))
JS
node wall.mjs || true
picture wallpaper || true
kill -0 $PID
grep -iE "\[(error|fatal)" "$JARVIS_USER_DATA_DIR/logs/jarvis.log" | head -20 || true
kill $PID

# Again on a Mac set to Hebrew: the window buttons are on the right and must not cover ours. Reported, not required.
sleep 3
defaults write com.jarvis.assistant AppleLanguages '("he-IL")'
export JARVIS_USER_DATA_DIR="$RUNNER_TEMP/jarvis-profile-he"
"$APP/Contents/MacOS/JARVIS" --remote-debugging-port=9334 > "$RUNNER_TEMP/jarvis2.out" 2>&1 &
PID=$!
sleep 25
cat > bar.mjs <<'JS'
const p = (await (await fetch('http://127.0.0.1:9334/json')).json()).find((x) => x.type === 'page')
const ws = new WebSocket(p.webSocketDebuggerUrl)
await new Promise((ok) => (ws.onopen = ok))
ws.onmessage = (m) => { console.log('top bar: ' + JSON.parse(m.data).result?.result?.value); process.exit(0) }
ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: `(() => { const b = document.querySelector('.topbar'); const r = [...b.querySelectorAll('button')].map((x) => x.getBoundingClientRect()); return b.className + ' | window ' + innerWidth + ' | buttons ' + Math.round(Math.min(...r.map((x) => x.left))) + '-' + Math.round(Math.max(...r.map((x) => x.right))) })()` } }))
JS
node bar.mjs || true
picture hebrew || true
kill $PID || true
