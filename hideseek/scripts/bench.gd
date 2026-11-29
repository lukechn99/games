class_name FarmBench
extends Node
## The phone benchmark (owner, 2026-11-29: "performance is pretty bad").
## Open the game with ?bench: you're the farmer at night with three hider
## bots, and the benchmark walks you along a fixed route (the yard, through
## the barn, round to the farmhouse and through it, out across the field to
## a far corner). Each setting gets the whole route, twice, in mirrored
## order after a warm-up pass that doesn't count (racing LEARNINGS: compare
## settings inside one run, so warming up and background work hit them all
## alike). It ends with a Copy result button: plain text to paste back.

var speed := 6.0                   # m/s along the route (tests run it faster)
## Round 2 (2026-11-29): the first run said only cutting everything was
## smooth once the phone was warm, so this compares the full farm with the
## phone set (Quality) and the phone set without the flashlight's shadow.
const SETTINGS := ["everything", "phone set", "phone, no torch shadow"]
const SETTLE := 2.0                # s ignored after each switch (it can hitch)
## Where the route goes (x, y, z: y is the floor). Through doors, not walls.
const ROUTE := [
	Vector3(0, 0, 24), Vector3(0, 0, 13), Vector3(0, 0, 3), Vector3(-4.5, 0, -5),
	Vector3(0, 0, -9), Vector3(0, 0, -15), Vector3(-9, 0, -16), Vector3(-12.5, 0, -4),
	Vector3(-12.6, 0, 1.5), Vector3(-15.5, 0.3, 1.5), Vector3(-19.5, 0.3, -1.0), Vector3(-22.5, 0.3, 2.5),
	Vector3(-19.0, 0.3, 0.5), Vector3(-15.5, 0.3, 1.5), Vector3(-11.0, 0, 6.0), Vector3(4, 0, 18),
	Vector3(18, 0, 14), Vector3(26, 0, -4), Vector3(24, 0, -24),
]

var game: Node3D                   # main.gd
var me: Player
var _plan: Array = []              # setting index per pass; -1 = warm-up
var _pass := 0
var _along := 0.0                  # metres along the route
var _route_len := 0.0
var _frames: Array[float] = []     # this pass: wall ms per frame
var _draws := 0.0
var _tris := 0.0
var _last_us := 0
var _results: Array = []
var report := ""                   # the finished result text           # [setting, fps, p95, late %, draws, tris k, valid]
var _paused := false
var _why: Array[String] = []       # what made the run not count
var _settle := 0.0
var _label: Label
var done := false
var _grass: Node3D
var _base_scale := 1.0


func _ready() -> void:
	process_physics_priority = 100   # after the player moves: we place them
	_plan = [-1]
	for i in SETTINGS.size():
		_plan.append(i)
	for i in range(SETTINGS.size() - 1, -1, -1):
		_plan.append(i)
	for i in ROUTE.size() - 1:
		_route_len += ROUTE[i].distance_to(ROUTE[i + 1])
	_grass = game.find_child("GrassTufts", true, false)
	if me == null:
		me = game.get("me")
	_base_scale = get_viewport().scaling_3d_scale
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	_label.position = Vector2(14, 90)
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	layer.add_child(_label)
	_apply(-1)


func _notification(what: int) -> void:
	# A phone call, the app switcher, a hidden tab: the run no longer counts.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_paused = true
		_why.append("the app lost focus in pass %d" % _pass)


func _physics_process(delta: float) -> void:
	if done or me == null:
		return
	_along += speed * delta
	var at := _point_at(_along)
	var ahead := _point_at(_along + 1.5)
	var d := ahead - at
	me.global_position = at + Vector3(0, 0.05, 0)
	me.velocity = Vector3.ZERO
	if Vector2(d.x, d.z).length() > 0.01:
		me.yaw = lerp_angle(me.yaw, atan2(-d.x, -d.z), 1.0 - exp(-6.0 * delta))
	me.pitch = -0.12


func _process(_delta: float) -> void:
	if done:
		return
	var now := Time.get_ticks_usec()
	if _last_us > 0 and _settle > 0.0:
		_settle -= (now - _last_us) / 1000000.0
	elif _last_us > 0:
		var ms := (now - _last_us) / 1000.0
		if ms > 1000.0:
			_paused = true             # the page stopped drawing for a while
			_why.append("a %.1f s frame in pass %d" % [ms / 1000.0, _pass])
		_frames.append(ms)
		_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_last_us = now
	var setting: int = _plan[_pass]
	_label.text = "Benchmark %d of %d: %s  (%d%%)\nPlease don't touch the phone." % [
		_pass, _plan.size() - 1, "warming up" if setting < 0 else SETTINGS[setting], int(100.0 * _along / _route_len)]
	if _along >= _route_len:
		_finish_pass()


func _finish_pass() -> void:
	var setting: int = _plan[_pass]
	if setting >= 0:
		_results.append(_stats(SETTINGS[setting]))
	_pass += 1
	_along = 0.0
	_frames.clear()
	_draws = 0.0
	_tris = 0.0
	_last_us = 0
	_settle = SETTLE
	if _pass >= _plan.size():
		_report()
		return
	_apply(_plan[_pass])


## Switch to a setting. -1 (warm-up) is the same as "everything".
func _apply(i: int) -> void:
	var name: String = SETTINGS[maxi(i, 0)]
	Quality.apply(game, "full" if name == "everything" else "phone")
	if me and me._torch:
		me._torch.shadow_enabled = Player.torch_shadows and name != "phone, no torch shadow"


func _stats(setting: String) -> Array:
	var n := maxi(1, _frames.size())
	var total := 0.0
	var late := 0
	for ms in _frames:
		total += ms
		if ms > 20.0:              # missed a 60 Hz refresh (16.7 ms), with slack
			late += 1
	var sorted := _frames.duplicate()
	sorted.sort()
	var p95: float = sorted[int(sorted.size() * 0.95)] if not sorted.is_empty() else 0.0
	return [setting, 1000.0 * n / maxf(total, 1.0), p95, 100.0 * late / n, _draws / n, _tris / n / 1000.0, not _paused]


func _point_at(dist: float) -> Vector3:
	var left := clampf(dist, 0.0, _route_len)
	for i in ROUTE.size() - 1:
		var seg: float = ROUTE[i].distance_to(ROUTE[i + 1])
		if left <= seg:
			return ROUTE[i].lerp(ROUTE[i + 1], left / maxf(seg, 0.001))
		left -= seg
	return ROUTE[ROUTE.size() - 1]


func _report() -> void:
	done = true
	Quality.apply(game, str(game.get("_quality")))
	var vp := get_viewport()
	var dpr := 1.0
	if OS.has_feature("web"):
		dpr = float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true))
	var lamps := get_tree().get_nodes_in_group("lamps").size()
	var lines := ["nb-bench build=%s screen=%dx%d dpr=%.1f scale=%.2f lamps=%d torch_shadow=%s grass=%s%s" % [
		BuildId.ID, vp.size.x, vp.size.y, dpr, _base_scale, lamps, Player.torch_shadows, _grass != null,
		"" if not _paused else " INVALID (%s: run it again)" % ", ".join(_why)]]
	lines.append("in order run:")
	for r in _results:
		lines.append("  %-16s fps=%.1f p95=%.0fms late=%.1f%% draws=%d tris=%dk" % [r[0], r[1], r[2], r[3], r[4], r[5]])
	lines.append("each setting (average of its two passes):")
	var avg := {}
	for r in _results:
		var a: Array = avg.get(r[0], [0.0, 0.0, 0.0, 0])
		avg[r[0]] = [a[0] + r[1], a[1] + r[3], a[2] + r[2], a[3] + 1]
	var base: Array = avg.get(SETTINGS[0], [0.0, 0.0, 0.0, 1])
	var base_fps: float = base[0] / maxf(1, base[3])
	for s in SETTINGS:
		var a: Array = avg.get(s, [0.0, 0.0, 0.0, 1])
		var fps: float = a[0] / maxf(1, a[3])
		lines.append("  %-16s fps=%.1f (%+.1f) late=%.1f%% p95=%.0fms" % [s, fps, fps - base_fps, a[1] / maxf(1, a[3]), a[2] / maxf(1, a[3])])
	var text := "\n".join(lines)
	report = text
	_label.text = "Benchmark done. Tap Copy result and paste it back.\n" + text
	print(text)
	_offer(text)


## A "Copy result" button on the page (like the kart racer's), and the text
## in window.__bench_text for tools.
static func _offer(text: String) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.__bench_text = %s;" % JSON.stringify(text), true)
	JavaScriptBridge.eval("""(function(t){
		var old=document.getElementById('nb-copy'); if(old) old.remove();
		var b=document.createElement('button');b.id='nb-copy';b.textContent='Copy result';
		b.style.cssText='position:fixed;left:50%%;bottom:24px;transform:translateX(-50%%);z-index:99;font:600 18px system-ui;padding:14px 22px;border-radius:12px;border:0;background:#ffd23f;color:#111';
		b.onclick=function(){
			var shown=function(){var a=document.createElement('textarea');a.value=t;a.readOnly=true;a.style.cssText='position:fixed;left:5%%;right:5%%;bottom:84px;width:90%%;height:160px;z-index:99;font:12px monospace';document.body.appendChild(a);a.focus();a.select();};
			if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t).then(function(){b.textContent='Copied'},shown)}else{shown()}
		};
		document.body.appendChild(b);
	})(%s);""" % JSON.stringify(text), true)
