#!/bin/bash
# Starts the published app ($DMG in w/) and takes pictures of the intro. Publishes nothing.
set -uo pipefail
cd w
[ -d "$RUNNER_TEMP/JARVIS.app" ] || { mkdir -p m2 && hdiutil attach "$DMG" -nobrowse -noautoopen -readonly -mountpoint "$PWD/m2" >/dev/null && ditto m2/JARVIS.app "$RUNNER_TEMP/JARVIS.app"; }
B="$RUNNER_TEMP/JARVIS.app/Contents/MacOS/JARVIS"
uname -m; sw_vers -productVersion
started() { for i in $(seq 1 60); do grep -q "started on darwin" "$1/logs/jarvis.log" 2>/dev/null && { echo "started after $i s"; return 0; }; sleep 1; done; echo "did not start"; return 1; }
cat > ask.mjs <<'JS'
const p = (await (await fetch('http://127.0.0.1:9333/json')).json()).find((x) => x.type === 'page' && !x.url.includes('wallpaper'))
const ws = new WebSocket(p.webSocketDebuggerUrl)
await new Promise((ok) => (ws.onopen = ok))
ws.onmessage = (m) => { console.log(process.argv[2] + ': ' + JSON.parse(m.data).result?.result?.value); process.exit(0) }
ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: "'reduce motion ' + matchMedia('(prefers-reduced-motion: reduce)').matches + ' | intro on screen ' + !!document.querySelector('.boot canvas') + ' | part ' + document.querySelector('.boot')?.dataset.part + ' | music ' + document.querySelector('.intro-canvas')?.dataset.music + ' | see my screen button ' + !!document.querySelector('.g-actions .lucide-scan-eye')" } }))
JS
export JARVIS_USER_DATA_DIR="$RUNNER_TEMP/a"
"$B" --remote-debugging-port=9333 >/dev/null 2>&1 & PID=$!
started "$JARVIS_USER_DATA_DIR" || exit 1
sleep 2; node ask.mjs "as this Mac is set"; kill $PID; sleep 4
export JARVIS_USER_DATA_DIR="$RUNNER_TEMP/b"
mkdir -p "$JARVIS_USER_DATA_DIR"
echo '{"onboardingComplete":true,"startup":{"launchAtLogin":true,"intro":true,"greeting":false}}' > "$JARVIS_USER_DATA_DIR/settings.json"
"$B" --remote-debugging-port=9333 --force-prefers-no-reduced-motion >/dev/null 2>&1 & PID=$!
started "$JARVIS_USER_DATA_DIR" || exit 1
node ask.mjs "motion allowed"
T=$(date +%s)
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  screencapture -x s.png && sips -s format jpeg -s formatOptions 45 -Z 800 s.png --out s.jpg >/dev/null && echo "PICTURE i$n-$(( $(date +%s) - T ))s $(base64 < s.jpg | tr -d '\n')"
  node ask.mjs "picture $n"
  sleep 1.5
done
node ask.mjs "after the pictures"
kill $PID
exit 0
