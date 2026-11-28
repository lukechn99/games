// Night at the Barn's phone controls (hideseek/web/touch.js, with nipplejs) in a
// phone-sized browser with touch: nothing on the loading screen, the stick
// and buttons once a round starts, and a thumb dragged on the left moves the
// farmer and stops them when lifted.
//
// Needs the game served (a web export with mobile.js, landscape.js, net.js,
// nipplejs.js and touch.js beside it):
//
//   GAME_URL=http://127.0.0.1:3200/hideseek/index.html node tests/e2e/hideseek-touch.mjs
import assert from 'node:assert/strict'
import { chromium } from 'playwright-core'

const GAME = process.env.GAME_URL ?? 'http://127.0.0.1:3200/hideseek/index.html'
const CHROME = process.env.CHROME ?? '/usr/bin/google-chrome'

const browser = await chromium.launch({ executablePath: CHROME, args: ['--no-sandbox'] })
const context = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, isMobile: true })
const page = await context.newPage()
page.on('pageerror', (e) => console.log('  [pageerror]', e.message))
const cdp = await context.newCDPSession(page)
const touch = (type, points) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: points.map(([x, y]) => ({ x, y, id: 1 })) })
const shown = () => page.evaluate(() => { const r = document.getElementById('hs-touch'); return !!r && getComputedStyle(r).display !== 'none' })
const me = () => page.evaluate(() => { const d = window.hsDebug; return d && d.seen[d.me] })
const dist = (a, b) => Math.hypot(a[0] - b[0], a[2] - b[2])

try {
  // A seeker in the seek phase (t=50 skips the hiding time), one bot.
  await page.goto(`${GAME}?role=seeker&t=50&bots=1&seed=3`)
  await page.waitForFunction(() => !!document.getElementById('hs-touch'), null, { timeout: 30000 })
  assert.equal(await shown(), false, 'no stick or buttons while the game loads')
  console.log('ok   nothing on the loading screen')

  await page.waitForFunction(() => window.hsDebug && window.hsDebug.phase === 'seek', null, { timeout: 120000 })
  // They show a few frames after the farm is drawn (slow in a test browser).
  await page.waitForFunction(() => getComputedStyle(document.getElementById('hs-touch')).display !== 'none', null, { timeout: 15000 }).catch(() => {})
  assert.equal(await shown(), true, 'the controls show once the round is on')
  const btns = await page.evaluate(() => [...document.querySelectorAll('.hs-btn')].map((b) => b.textContent))
  assert.ok(btns.includes('Lasso') && btns.includes('Jump'), `a seeker's buttons (${btns})`)
  console.log('ok   the stick and the farmer\'s buttons show in the round')

  // A thumb lands low on the left and pushes up (forward), held 3 s.
  const start = await me()
  await touch('touchStart', [[170, 300]])
  for (let i = 1; i <= 8; i++) {
    await touch('touchMove', [[170, 300 - i * 8]])
    await page.waitForTimeout(30)
  }
  const pushed = JSON.parse(await page.evaluate(() => window.hsTouch.take()))
  assert.ok(pushed.held && pushed.y > 0.7 && Math.abs(pushed.x) < 0.2, `the stick reads forward while held (${JSON.stringify(pushed)})`)
  await page.waitForTimeout(3000)
  const moved = await me()
  assert.ok(dist(start, moved) > 1.0, `the farmer walked (${JSON.stringify(start)} -> ${JSON.stringify(moved)})`)
  console.log(`ok   dragging the stick walks the farmer (${dist(start, moved).toFixed(1)} m)`)

  await touch('touchEnd', [])
  await page.waitForTimeout(400)
  const released = JSON.parse(await page.evaluate(() => window.hsTouch.take()))
  assert.ok(!released.held && released.x === 0 && released.y === 0, `the stick lets go (${JSON.stringify(released)})`)
  const stopA = await me()
  await page.waitForTimeout(1500)
  const stopB = await me()
  assert.ok(dist(stopA, stopB) < 0.3, `the farmer stops when the thumb lifts (${JSON.stringify(stopA)} -> ${JSON.stringify(stopB)})`)
  console.log('ok   lifting the thumb stops the farmer')

  // A swipe on the right half doesn't grab the stick (it's for looking).
  await touch('touchStart', [[650, 200]])
  await touch('touchMove', [[600, 200]])
  const look = JSON.parse(await page.evaluate(() => window.hsTouch.take()))
  await touch('touchEnd', [])
  assert.ok(!look.held, 'a swipe on the right is left for looking around')
  console.log('ok   swipes on the right are left for looking around')
  console.log('\nphone controls: all passed')
} finally {
  await browser.close()
}
