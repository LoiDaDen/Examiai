#!/usr/bin/env bash
# Check the actual standalone image without exposing a port or accessing production data.
set -Eeuo pipefail
image="${1:?image required}"
id="$(docker run --detach --network none --env APP_ENV=production "$image")"
cleanup() {
  local rc=$?
  if (( rc != 0 )); then docker logs --tail 40 "$id" >&2 || true; fi
  docker rm -f "$id" >/dev/null || true
}
trap cleanup EXIT
docker exec "$id" sh -ec 'test -s server.js && test -d .next/static && test -d public && command -v pdftotext'
docker exec -i "$id" node - <<'NODE'
const wait = require('node:timers/promises').setTimeout;
async function check() {
  for (let i = 0; i < 30; i++) {
    try {
      const r = await fetch('http://127.0.0.1:3000/api/health', {signal: AbortSignal.timeout(2000)});
      const data = await r.json();
      if (r.status === 200 && data.status === 'ok' && data.service === 'examinai-production') {
        console.log('IMAGE HEALTH PASS');
        return;
      }
    } catch { /* server still starting */ }
    await wait(1000);
  }
  throw Error('Production image failed its health check');
}
check().catch(e => { console.error(e.message); process.exitCode = 1; });
NODE
