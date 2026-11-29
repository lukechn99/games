/**
 * End-to-end test of Night at the Barn (the hide-and-seek game) in a real room: two people in separate
 * Chrome instances plus a computer player, peer to peer through a local
 * PeerJS broker (set up as for run.mjs, with the game exported to
 * public/hideseek, with mobile.js, landscape.js, net.js and touch.js copied
 * beside it). Serve with clean URLs off, or the game loses its ?room=1:
 *
 *   echo '{"cleanUrls": false}' > /tmp/serve.json
 *   npx serve out -l 3100 -c /tmp/serve.json &
 *   APP_URL=http://127.0.0.1:3100/index.html node tests/e2e/hideseek.mjs
 *
 * CONSOLE=1 also shows the pages' console warnings and errors.
 *
 * Each game publishes what it sees as window.hsDebug (main.gd), which this
 * reads from inside each player's game frame.
 */
import { chromium } from 'playwright-core'
import assert from 'node:assert/strict'
import { mkdirSync } from 'node:fs'

const URL = process.env.APP_URL ?? 'http://127.0.0.1:3100/'
const SHOTS = process.env.SHOTS_DIR
const CHROME = process.env.CHROME ?? '/usr/bin/google-chrome'
if (SHOTS) mkdirSync(SHOTS, { recursive: true })

const browser = await chromium.launch({
  executablePath: CHROME,
  args: ['--disable-features=WebRtcHideLocalIpsWithMdns', '--no-sandbox', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
})
const T = 30_000
const log = (msg) => console.log(`  ✓ ${msg}`)
let step = 0
const shot = async (p, name) => SHOTS && p.page.screenshot({ path: `${SHOTS}/${String(++step).padStart(2, '0')}-${name}.png` })

async function open(name) {
  const context = await browser.newContext({ viewport: { width: 1000, height: 600 } })
  const page = await context.newPage()
  page.on('pageerror', (e) => console.log(`  [${name} pageerror]`, e.message))
  // CONSOLE=1: show the pages' console warnings and errors too.
  if (process.env.CONSOLE) page.on('console', (m) => { if (m.type() !== 'log' && m.type() !== 'info' && m.type() !== 'debug') console.log(`  [${name} ${m.type()}]`, m.text().slice(0, 200)) })
  page.on('dialog', (d) => d.accept())
  return { name, context, page }
}

async function waitPlayers(p, n) {
  await p.page.getByRole('heading', { name: new RegExp(`^Players ${n}$`) }).waitFor({ timeout: T })
}

function gameFrame(p) {
  return p.page.frames().find((f) => f.url().includes('/hideseek/'))
}

/** The game's own summary (window.hsDebug), once it has one matching `ok`. */
async function debug(p, ok = (d) => d.round >= 1, timeout = 120_000) {
  const end = Date.now() + timeout
  while (Date.now() < end) {
    const f = gameFrame(p)
    const d = f && (await f.evaluate(() => window.hsDebug ?? null).catch(() => null))
    if (d && ok(d)) return d
    await p.page.waitForTimeout(500)
  }
  throw new Error(`${p.name}: game never reported the expected state`)
}

const dist = (a, b) => Math.hypot(a[0] - b[0], a[2] - b[2])

try {
  console.log('Room')
  const host = await open('Hana')
  await host.page.goto(URL)
  await host.page.fill('#name', host.name)
  await host.page.getByRole('button', { name: 'Create a room' }).click()
  await host.page.getByText('Room open').waitFor({ timeout: T })
  const code = (await host.page.locator('.ticket p').nth(1).textContent()).trim()
  const guest = await open('Ari')
  await guest.page.goto(`${URL}?room=${code}`)
  await guest.page.fill('#name', guest.name)
  await guest.page.getByRole('button', { name: 'Join', exact: true }).click()
  await waitPlayers(host, 2)
  await host.page.getByRole('radio', { name: /Night at the Barn/ }).click()
  await host.page.getByRole('button', { name: 'Add a computer player' }).click()
  await host.page.getByRole('button', { name: 'Add a computer player' }).click()
  await waitPlayers(host, 4)
  await waitPlayers(guest, 4)
  log('two people and two computer players in a room, Night at the Barn picked')
  await host.page.getByRole('button', { name: 'Start Night at the Barn' }).click()

  console.log('Round')
  const [h, g] = await Promise.all([debug(host), debug(guest)])
  assert.equal(h.round, g.round)
  assert.deepEqual(h.roles, g.roles, 'both games agree who seeks and who hides')
  assert.deepEqual(h.kinds, g.kinds, 'and what everyone is')
  assert.equal(Object.keys(h.roles).length, 4)
  assert.equal(Object.values(h.roles).filter((r) => r === 'seeker').length, 1, 'four players: one seeker')
  assert.ok(h.host && !g.host && h.bots === 2 && g.bots === 0, `the host runs both bots (host ${h.host}/${g.host}, bots ${h.bots}/${g.bots})`)
  log(`round ${h.round} dealt the same on both: ${JSON.stringify(h.roles)}`)
  await shot(host, 'host-round')
  await shot(guest, 'guest-round')

  // Count position messages at each hop, to say where any go missing:
  // the guest's game -> its page, and the host's page -> its game.
  await guest.page.evaluate(() => {
    window.__fromGame = 0
    window.addEventListener('message', (e) => { if (e.data?.source === 'hideseek' && e.data.kind === 'relay') window.__fromGame++ })
  })
  await host.page.evaluate(() => {
    const w = document.querySelector('iframe[title="Night at the Barn"]').contentWindow
    window.__toGame = 0
    w.addEventListener('message', (e) => { if (e.data?.source === 'game-night' && e.data.kind === 'relay') window.__toGame++ })
  })
  // The guest walks forward; the host should see them move there.
  const before = (await debug(guest)).seen[g.me]
  await guest.page.locator('iframe[title="Night at the Barn"]').click({ position: { x: 500, y: 300 } })
  const role = g.roles[g.me]
  if (role === 'seeker') {
    await debug(guest, (d) => d.phase === 'seek', 70_000)       // seekers wait out the hide phase
  }
  // (Software rendering runs these games at a frame or two a second, in
  // slow motion, so walk until the guest has gone a metre and a half, up to
  // 40 s, then give the host's view time to catch up.)
  await guest.page.keyboard.down('KeyW')
  await debug(guest, (d) => dist(before, d.seen[g.me]) > 1.5, 40_000).catch(() => null)
  await guest.page.keyboard.up('KeyW')
  // Where the guest's own game has them over the next few seconds (shown
  // if the host's view disagrees).
  const after = []
  for (let i = 0; i < 6; i++) {
    after.push((await debug(guest)).seen[g.me].map((v) => v.toFixed(2)).join(','))
    await guest.page.waitForTimeout(500)
  }
  await guest.page.waitForTimeout(1000)
  const gNow = (await debug(guest)).seen[g.me]
  const hd = await debug(host, (d) => dist(d.seen[g.me], gNow) < 0.6, 40_000).catch(() => null)
  const hView = hd ? hd.seen[g.me] : (await debug(host)).seen[g.me]
  const traffic = async () => {
    const [x, y] = await Promise.all([debug(host), debug(guest)])
    const fromGame = await guest.page.evaluate(() => window.__fromGame)
    const toGame = await host.page.evaluate(() => window.__toGame)
    return `guest after stopping: ${after.join(' | ')}; guest game sent ${y.sent}, its page got ${fromGame}, host page passed on ${toGame}, host game got ${x.got}, fps ${x.fps ?? '?'}/${y.fps ?? '?'}`
  }
  assert.ok(dist(before, gNow) > 1.0, `the guest moved (${JSON.stringify(before)} -> ${JSON.stringify(gNow)}; ${await traffic()})`)
  assert.ok(dist(gNow, hView) < 0.6, `the host sees the guest where they are (${JSON.stringify(gNow)} vs ${JSON.stringify(hView)}; ${await traffic()})`)
  log(`the guest walked ${dist(before, gNow).toFixed(1)} m; the host sees them within ${dist(gNow, hView).toFixed(2)} m`)

  // A human hider rerolls; the other game sees the new prop.
  const people = [host, guest]
  const ids = [h.me, g.me]
  const hi = ids.findIndex((id) => h.roles[id] === 'hider')
  if (hi >= 0) {
    const p = people[hi]
    const other = people[1 - hi]
    const id = ids[hi]
    const was = h.kinds[id]
    await p.page.locator('iframe[title="Night at the Barn"]').click({ position: { x: 500, y: 300 } })
    await p.page.keyboard.press('KeyF')
    const seen = await debug(other, (d) => d.kinds[id] !== was, 15_000)
    log(`${p.name} rerolled from ${was} to ${seen.kinds[id]}; ${other.name}'s game shows it`)
  }

  // The bots, run by the host, move on the guest's screen too.
  const botIds = Object.keys(h.roles).filter((id) => !ids.includes(id))
  const startSeen = g.seen          // where everyone was when the round began
  await debug(host, (d) => d.phase === 'seek', 70_000)
  await host.page.waitForTimeout(4000)
  // A walking bot is always a little behind on the guest's screen (the
  // positions take a moment to arrive, and test browsers run in slow
  // motion), so the guest should show each bot where the host had it at
  // some point in the last few seconds.
  const trail = []
  for (let i = 0; i < 8; i++) {
    trail.push(await debug(host))
    await host.page.waitForTimeout(500)
  }
  const hb = trail[trail.length - 1]
  const gb = await debug(guest)
  for (const id of botIds) {
    const near = Math.min(...trail.map((d) => dist(d.seen[id], gb.seen[id])))
    assert.ok(near < 0.8, `bot ${id} is where the host had it moments ago (guest ${JSON.stringify(gb.seen[id])}, nearest ${near.toFixed(2)} m)`)
  }
  const moved = botIds.filter((id) => dist(startSeen[id], gb.seen[id]) > 1.0)
  assert.ok(moved.length >= 1, 'the bots have gone somewhere (hid or started hunting)')
  log(`bots run on the host and show up in the same places for the guest (${moved.length} moved)`)
  await shot(host, 'host-seek')
  await shot(guest, 'guest-seek')

  // Lassos: whoever seeks throws; the other game sees the ropes fly.
  const seekerId = Object.keys(hb.roles).find((id) => hb.roles[id] === 'seeker')
  if (botIds.includes(seekerId)) {
    const s = await debug(guest, (d) => d.shotsSeen > 0, 90_000)
    log(`the farmer bot's lassos show on the guest's screen (${s.shotsSeen} so far)`)
  } else {
    const shooter = seekerId === h.me ? host : guest
    const watcher = shooter === host ? guest : host
    const frame = shooter.page.locator('iframe[title="Night at the Barn"]')
    for (let i = 0; i < 4; i++) {
      await frame.click({ position: { x: 500, y: 300 } })
      await shooter.page.waitForTimeout(400)
    }
    const s = await debug(watcher, (d) => d.shotsSeen > 0, 20_000)
    log(`${shooter.name}'s lassos show on ${watcher.name}'s screen (${s.shotsSeen})`)
  }
  console.log('\nNight at the Barn multiplayer: all checks passed')
} catch (e) {
  console.error('\nFAILED:', e.message)
  process.exitCode = 1
} finally {
  await browser.close()
}
