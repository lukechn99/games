// Night at the Barn's phone controls, drawn and handled by the page (not by
// Godot): a movement stick on the left and buttons on the right.
//
// The stick is nipplejs (nipplejs.js, loaded before this file), an
// established virtual-joystick library that already deals with iPhone
// Safari's touch quirks: it appears wherever the left thumb lands, follows
// the thumb past its edge, and vanishes on release. (Owner, 2026-11-28:
// "there should be a better way to make a joystick"; the hand-written
// sticks before it were unreliable on iPhone.)
//
// Nothing shows until the game says which role you're playing (setRole),
// so the loading screen stays clear. Swipes on the right still reach the
// game, for looking around.
//
// The game polls window.hsTouch.take() every frame: {"x", "y", "p": [presses],
// "held"} (x right, y forward, each -1..1) and sets the buttons with setRole().
(function () {
  if (!(matchMedia('(pointer: coarse)').matches || 'ontouchstart' in window)) return
  if (!window.nipplejs) return
  var SIZE = 120                   // stick size, CSS px
  var move = { x: 0, y: 0 }
  var held = false
  var presses = []
  var role = ''
  var stick = null

  var css = document.createElement('style')
  css.textContent =
    '#hs-touch{position:fixed;inset:0;z-index:50;pointer-events:none;-webkit-user-select:none;user-select:none;' +
    '-webkit-touch-callout:none;font:600 15px system-ui,sans-serif;color:#fff;display:none}' +
    // In from the left edge and clear of the top HUD: iPhone Safari holds
    // back touches near the edges while it checks for its own swipes.
    '#hs-zone{position:absolute;left:24px;top:22%;width:42%;bottom:18px;pointer-events:auto;touch-action:none}' +
    '#hs-hint{position:absolute;width:' + SIZE + 'px;height:' + SIZE + 'px;border-radius:50%;' +
    'border:2px dashed rgba(255,255,255,.45);display:flex;align-items:center;justify-content:center;font-size:13px;opacity:.8;pointer-events:none}' +
    '.hs-btn{position:absolute;border-radius:50%;border:2px solid rgba(255,255,255,.65);background:rgba(255,255,255,.18);' +
    'display:flex;align-items:center;justify-content:center;text-align:center;line-height:1.05;pointer-events:auto;touch-action:none}' +
    '.hs-btn.down{background:rgba(255,255,255,.4)}' +
    '#hs-zone .back{border:2px solid rgba(255,255,255,.6);box-sizing:border-box}'
  document.head.appendChild(css)

  var root = document.createElement('div')
  root.id = 'hs-touch'
  var zone = document.createElement('div')
  zone.id = 'hs-zone'
  var hint = document.createElement('div')
  hint.id = 'hs-hint'
  hint.textContent = 'Move'
  zone.appendChild(hint)
  root.appendChild(zone)
  var buttons = document.createElement('div')
  root.appendChild(buttons)

  // A faint ring where a thumb would naturally rest, until the first touch.
  function placeHint() {
    var r = zone.getBoundingClientRect()
    hint.style.left = Math.max(0, Math.min(r.width * 0.35, 150) - SIZE / 2) + 'px'
    hint.style.top = r.height - SIZE - Math.max(30, r.height * 0.18) + 'px'
  }

  function startStick() {
    if (stick) return
    stick = window.nipplejs.create({
      zone: zone,
      mode: 'dynamic',
      size: SIZE,
      color: { front: 'rgba(255,255,255,0.55)', back: 'rgba(255,255,255,0.16)' },
      fadeTime: 80,
      multitouch: false,
      follow: true,
      restOpacity: 0.6,
    })
    stick.on('start', function () {
      held = true
      hint.style.display = 'none'
    })
    stick.on('move', function (e) {
      var d = e.data                        // nipplejs 1.x: one event, data inside
      if (!d || !d.angle) return
      var f = Math.min(1, d.force || 0)
      if (f < 0.08) f = 0                   // a little dead zone at the centre
      move = { x: Math.cos(d.angle.radian) * f, y: Math.sin(d.angle.radian) * f }
    })
    stick.on('end', function () {
      held = false
      move = { x: 0, y: 0 }
    })
  }

  // Safari interruptions (a call, the tab hidden) can swallow the release.
  window.addEventListener('blur', function () { held = false; move = { x: 0, y: 0 } })

  var LAYOUTS = {
    seeker: [['fire', 'Lasso', 124, 0, 0], ['trap', 'Trap', 80, -20, -135], ['jump', 'Jump', 92, -150, 30]],
    hider: [['reroll', 'Switch<br>prop', 100, 0, 0], ['lock', 'Lock', 80, -20, -135], ['decoy', 'Decoy', 80, -130, -95], ['jump', 'Jump', 92, -150, 30]],
  }
  function layoutButtons() {
    buttons.innerHTML = ''
    var spec = LAYOUTS[role] || []
    var k = Math.max(0.7, Math.min(1.25, innerHeight / 400))
    var bx = innerWidth - 80 * k
    var by = innerHeight - 105 * k
    spec.forEach(function (b) {
      var el = document.createElement('div')
      el.className = 'hs-btn'
      var size = b[2] * 0.62 * k
      el.style.width = el.style.height = size + 'px'
      el.style.left = bx + b[3] * 0.62 * k - size / 2 + 'px'
      el.style.top = by + b[4] * 0.62 * k - size / 2 + 'px'
      el.innerHTML = b[1]
      el.style.fontSize = (b[0] === 'fire' ? 17 : 13) * k + 'px'
      el.addEventListener('touchstart', function (e) {
        e.preventDefault()
        presses.push(b[0])
        el.classList.add('down')
      }, { passive: false })
      var up = function (e) { e.preventDefault(); el.classList.remove('down') }
      el.addEventListener('touchend', up, { passive: false })
      el.addEventListener('touchcancel', up, { passive: false })
      buttons.appendChild(el)
    })
  }

  window.hsTouch = {
    take: function () {
      var out = JSON.stringify({ x: move.x, y: move.y, p: presses, held: held })
      presses = []
      return out
    },
    // '' hides everything (loading, between games); a role shows the stick
    // and that role's buttons.
    setRole: function (r) {
      if (r === role) return
      role = r
      root.style.display = r ? 'block' : 'none'
      layoutButtons()
      if (r) {
        startStick()
        placeHint()
      }
    },
  }
  function onResize() {
    layoutButtons()
    if (role) placeHint()
  }
  window.addEventListener('resize', onResize)
  if (window.visualViewport) window.visualViewport.addEventListener('resize', onResize)
  function mount() { document.body.appendChild(root) }
  if (document.body) mount()
  else document.addEventListener('DOMContentLoaded', mount)
})()
