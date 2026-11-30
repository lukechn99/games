extends Node3D
## Night at the Barn (was Hide and Seek; design doc). The round comes from a Session: the Game
## Night room's rules (?room=1) or solo practice (you and three bots, the
## same rules run here). Every round deals roles at random.
##
## Everyone in the round is a Player node: you (controlled, with the
## camera), other people (following their relayed positions), and bots
## (driven by Bots brains, only on the host's game; others see them through
## the host's relay). Positions go out ~12 times a second; each lasso
## throw is relayed so everyone sees the rope fly; whoever threw decides
## whether it caught someone and tells the rules.
##
## Test links (practice): ?role=hider|seeker, ?hide=SECONDS, ?t=SECONDS
## (start the clock there), ?slow=K (game speed, for pictures), ?bots=N, ?at=X,Z[,Y]&look=YAW,PITCH (degrees),
## ?quality=full|phone (Quality), ?day (the sunny farm instead of night), ?seed=N, ?sparknow, ?relief=off, ?shadows=off, ?grass=off, ?lamps=off (each =on to
## force it where there is no graphics card), ?ambient=E&sunscale=K.

const PRACTICE_HIDE := 15.0      # practice hides for 15 s; rooms use 45
const SEND_EVERY := 1.0 / 12.0

var session: Session
var hud: Hud
var me: Player
var roster := {}                 # id -> Player
var brains := {}                 # id -> Bots.Seeker | Bots.Hider (host only)
var bursts: Array = []
var _round := -1
var _next_burst := 0
var _rng := RandomNumberGenerator.new()
var _query := {}
var _lassos := {}                # id -> Lasso out now (one each)
var throws := {}                 # id -> lassos thrown this game (tests)
var _send_t := 0.0
var _warm := 0
var _warm_nodes: Array[Node] = []
var _nav: NavigationRegion3D
var _scenery: Array = []         # [StaticBody3D, centre] for bots to suspect
var _shown_over := false
var _known: Dictionary = {}      # id -> {role, prop} last seen, to spot changes
var _decoys := {}                # decoy id -> its solid body (with the mesh)
var _decoyed := {}               # hider bots that have dropped their decoys
var _traps := {}                 # trap id -> its mesh (farmers see them)
var _springs_seen := 0           # sprung traps already announced
var _sprung := {}                # trap ids this game has reported sprung
var _bot_trap_t := {}            # farmer bot id -> seconds to its next trap
var _debug_t := 0.0
var _bench: FarmBench            # ?bench: the phone benchmark
var _insides := {}
var _quality := "full"             # Quality set to use (applied once the farm is built)                # building -> nodes of its inside (TestBarn.cull_insides)
var _shots_seen := 0             # others' shots shown here
var _sent := 0
var _got := 0


func _ready() -> void:
	if _query.is_empty():           # tests may set the options beforehand
		_query = _read_query()
	# No graphics card (software drawing, as in headless test browsers):
	# leave out the extras so the game still runs at a few frames a second.
	# Real phones and computers never take this path.
	var soft := _software_drawing()
	if soft:
		# Draw the 3D view at half size: pixels are most of the cost there.
		get_viewport().scaling_3d_scale = 0.5
	var extra := "off" if soft else "on"
	Props.relief = _query.get("relief", "on") != "off"
	Meadow.enabled = _query.get("grass", extra) != "off"
	Props.house_lamps = _query.get("lamps", extra) != "off"
	TestBarn.night = not _query.has("day")
	_quality = str(_query.get("quality", Quality.default_for_device()))
	Player.torch_shadows = _query.get("torchshadow", "off" if soft else "on") != "off"
	var shadows: bool = _query.get("shadows", extra) != "off"
	TestBarn.shadow_split = int(_query.get("splits", "1"))
	TestBarn.environment(self, shadows, float(_query.get("sunscale", "-1")), float(_query.get("ambient", "-1")))
	TestBarn.build(self)
	Quality.apply(self, _quality)
	for body in get_node("Scenery").get_children():
		if body is StaticBody3D:
			_scenery.append([body, body.global_position + body.global_basis.y * Props.size(body.get_meta("prop")).y * 0.5])
	hud = Hud.new()
	add_child(hud)
	hud.shadows_on = shadows
	if _query.has("touch"):          # test switch: the phone layout on a computer
		hud.controls.touching = true
	session = Session.new()
	add_child(session)
	session.changed.connect(_sync)
	session.relayed.connect(_on_relay)
	var in_room := OS.has_feature("web") and _query.has("room")
	var hide_ms := float(_query.get("hide", str(PRACTICE_HIDE))) * 1000.0
	session.start(in_room, int(_query.get("bots", "3")), hide_ms, int(_query.get("seed", "0")), float(_query.get("t", "0")) * 1000.0)
	if not in_room and _query.has("bench"):
		# The phone benchmark (bench.gd): you farm at night, the seeking
		# starts at once and the round lasts as long as the run.
		_query["role"] = "seeker"
		session.state["hideMs"] = 800.0
		session.state["seekMs"] = 3600000.0
	if not in_room and _query.has("role"):
		_force_role(_query["role"])
	_rng.seed = hash(["game", int(_query.get("seed", "0"))])
	if _query.has("lineup"):
		_lineup()
	if not in_room and _query.has("bench"):
		_bench = FarmBench.new()
		_bench.game = self
		add_child(_bench)
	if _query.has("slow"):
		Engine.time_scale = clampf(float(_query["slow"]), 0.05, 1.0)   # for pictures
	hud.toast("Joining the round…" if in_room else "Practice: you and %d bots" % int(_query.get("bots", "3")), 3.0)
	hud.cover(true)
	_warm = 12


## Practice test links: put you on the side asked for.
func _force_role(want: String) -> void:
	var s := session.state
	if s["members"]["me"]["role"] == want:
		return
	for id in s["members"]:
		if s["members"][id]["role"] == want:
			var a: Dictionary = s["members"][id]
			s["members"][id] = s["members"]["me"]
			s["members"]["me"] = a
			s["hidersAtStart"] = s["seats"].filter(func(x): return s["members"][x]["role"] == "hider")
			return


## Test link ?lineup: four farmhands in front of the yard camera, one
## idle, two walking on the spot, one jumping (for pictures of the seeker).
var _line: Array = []
var _line_t := 0.0


func _software_drawing() -> bool:
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	if OS.has_feature("web"):
		# Browsers report "WebKit WebGL"; the real adapter is behind an extension.
		gpu = str(JavaScriptBridge.eval("(function(){try{var g=document.createElement('canvas').getContext('webgl2');var e=g&&g.getExtension('WEBGL_debug_renderer_info');return e?g.getParameter(e.UNMASKED_RENDERER_WEBGL):''}catch(x){return ''}})()", true)).to_lower()
	return gpu.contains("swiftshader") or gpu.contains("llvmpipe") or gpu.contains("software")


func _lineup() -> void:
	for i in 4:
		var f := Farmhand.new()
		f.colour = Farmhand.colour_at(i)
		f.position = Vector3(-2.4 + i * 1.6, 0, 15.5)
		f.rotation.y = PI - 0.45 + i * 0.3     # facing the camera in the yard
		f.holding_torch = i % 2 == 0
		add_child(f)
		_line.append(f)


func _animate_lineup(delta: float) -> void:
	_line_t += delta
	for i in _line.size():
		var f: Farmhand = _line[i]
		var base := Vector3(-2.4 + i * 1.6, 0, 15.5)
		var pos := base
		var floor := 1
		if i == 1 or i == 2:
			pos += f.basis * Vector3(0, 0, -1) * _line_t * (2.5 if i == 1 else 4.5)
		if i == 3:
			var j := fmod(_line_t, 1.2)
			pos.y = maxf(0.0, 7.2 * j - 10.0 * j * j)
			floor = 1 if pos.y <= 0.0 else 0
		f.animate(delta, pos, floor)
		f.position = Vector3(base.x, pos.y, base.z)


func _now_s() -> float:
	return session.now_ms() / 1000.0


## Seconds into the round.
func _t() -> float:
	return HideRules.elapsed(session.state, session.now_ms()) / 1000.0


# --------------------------------------------------------------- rounds --

func _sync() -> void:
	var s := session.state
	if s.is_empty():
		return
	if int(s["round"]) != _round:
		_new_round()
	else:
		_update_members()
	_sync_decoys()
	_sync_traps()


func _new_round() -> void:
	var s := session.state
	_round = int(s["round"])
	_shown_over = false
	_springs_seen = 0
	_sprung.clear()
	_bot_trap_t.clear()
	for l in _lassos.values():
		if is_instance_valid(l):
			l.queue_free()
	_lassos.clear()
	for n in roster.values():
		n.queue_free()
	roster.clear()
	brains.clear()
	_known.clear()
	for d in _decoys.values():
		d.queue_free()
	_decoys.clear()
	_decoyed.clear()
	me = null
	if session.is_host and _nav == null and _has_bots():
		_nav = TestBarn.navigation(self)
	var seats: Array = s["seats"]
	var by_role := {"hider": 0, "seeker": 0}
	for id in seats:
		if not s["members"].has(id):
			continue
		var m: Dictionary = s["members"][id]
		var p := Player.new()
		p.id = id
		p.role = m["role"]
		p.kind = m["prop"]
		p.shirt = Farmhand.colour_at(seats.find(id))
		var mine: bool = id == session.me
		var bot: bool = session.is_bot(id) or (not session.in_room and id != "me")
		var run_bot: bool = bot and session.is_host
		p.controlled = mine or (run_bot and p.role == "seeker")
		p.has_camera = mine
		p.remote = not mine and not run_bot
		if mine:
			p.input = hud.controls.input
		# Seekers start in the yard; hiders in the middle of the barn.
		var i: int = by_role[p.role]
		by_role[p.role] = i + 1
		if p.role == "seeker":
			p.position = Vector3(-3.0 + i * 1.5, 0, 18.5)
		else:
			p.position = Vector3(-2.0 + (i % 4) * 1.3, 0, 1.0 - (i / 4) * 1.3)
		add_child(p)
		roster[id] = p
		_known[id] = {"role": m["role"], "prop": m["prop"]}
		if mine:
			me = p
			if _query.has("at"):
				var a: PackedStringArray = _query["at"].split(",")
				p.position = Vector3(float(a[0]), float(a[2]) if a.size() > 2 else 0.0, float(a[1]))
			if _query.has("look"):
				var l: PackedStringArray = _query["look"].split(",")
				p.yaw = deg_to_rad(float(l[0]))
				p.pitch = deg_to_rad(float(l[1])) if l.size() > 1 else 0.0
		elif p.role == "seeker":
			_label(p, session.name_of(id))
		if run_bot:
			_give_brain(id, p)
	if me == null:
		# Watching (joined mid-match): a seeker.
		me = Player.new()
		me.id = session.me
		me.role = "seeker"
		me.controlled = true
		me.has_camera = true
		me.input = hud.controls.input
		me.position = Vector3(0, 0, 18.5)
		add_child(me)
	hud.controls.set_role(me.role)
	TestBarn.night_vision(me.role == "hider")
	bursts = HideRules.bursts(s)
	if _query.has("sparknow") and _round == 1:
		var at := _t() + 1.0
		for id in s["hidersAtStart"]:
			bursts.push_front({"at": at, "id": id})
			at += HideRules.SPARK_GAP
		bursts.sort_custom(func(a, b): return a["at"] < b["at"])
	_next_burst = 0
	var t := _t()
	while _next_burst < bursts.size() and bursts[_next_burst]["at"] <= t:
		_next_burst += 1
	if s["members"].has(session.me):
		var m: Dictionary = s["members"][session.me]
		var seekers := HideRules.ids(s, "seeker").size()
		var nh := HideRules.ids(s, "hider").size()
		hud.toast("Round %d: you're a seeker. Find %d hider%s" % [_round, nh, "" if nh == 1 else "s"] if m["role"] == "seeker"
			else "Round %d: you're a hider, a %s. Hide! (%d seeker%s)" % [_round, Props.display_name(m["prop"]).to_lower(), seekers, "" if seekers == 1 else "s"], 4.0)
	else:
		hud.toast("Watching this round; you'll play the next", 4.0)
	if _bench:
		_bench.me = me


func _has_bots() -> bool:
	if not session.in_room:
		return true
	for p in session.players:
		if bool(p.get("bot", false)):
			return true
	return false


func _give_brain(id: String, p: Player) -> void:
	var seed := hash([id, _round])
	if p.role == "seeker":
		brains[id] = Bots.Seeker.new(p, session.bot_level(id), _nav.get_navigation_map() if _nav else RID(), seed)
	else:
		brains[id] = Bots.Hider.new(p, seed)


func _label(p: Player, text: String) -> void:
	var l := Label3D.new()
	l.name = "Name"
	l.text = text
	l.position = Vector3(0, 1.95, 0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 40
	l.pixel_size = 0.005
	l.outline_size = 10
	l.no_depth_test = false
	p.add_child(l)


## Rerolls and finds come back in the state: change the bodies to match.
func _update_members() -> void:
	var s := session.state
	for id in roster.keys():
		var p: Player = roster[id]
		if not s["members"].has(id):
			p.queue_free()
			roster.erase(id)
			brains.erase(id)
			continue
		var m: Dictionary = s["members"][id]
		var was: Dictionary = _known.get(id, {})
		if was.get("role") == m["role"] and was.get("prop") == m["prop"]:
			continue
		var found: bool = was.get("role") == "hider" and m["role"] == "seeker"
		_known[id] = {"role": m["role"], "prop": m["prop"]}
		p.set_role(m["role"], m["prop"])
		if found:
			Sparks.burst(self, p.global_position + Vector3(0, 0.6, 0), false)
			var by := ""
			for f in s["finds"]:
				if f["hider"] == id:
					by = f["seeker"]
			if p == me:
				hud.toast("%s found you! Now you're a seeker" % session.name_of(by), 3.5)
				hud.controls.set_role("seeker")
				TestBarn.night_vision(false)
			else:
				hud.toast("%s found %s" % [("You" if by == session.me else session.name_of(by)), session.name_of(id)], 2.5)
				if p.get_node_or_null("Name") == null:
					_label(p, session.name_of(id))
			if brains.has(id) and session.is_host:
				p.controlled = true
				p.set_physics_process(true)
				p.velocity = Vector3.ZERO
				_give_brain(id, p)
		elif p == me:
			hud.toast("You're a %s now" % Props.display_name(m["prop"]).to_lower(), 1.8)


# ----------------------------------------------------------------- play --

func _process(delta: float) -> void:
	if not _line.is_empty():
		_animate_lineup(delta)
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			_warm_up_done()
		elif _warm == 6 and me:
			_warm_up()
	var s := session.state
	if s.is_empty() or me == null:
		return
	var now := session.now_ms()
	var t := _t()
	var ph := HideRules.phase(s, now)
	var mine: Dictionary = s["members"].get(session.me, {})
	me.frozen = me.role == "seeker" and ph == "hide"
	for id in roster:
		if brains.has(id) and roster[id].role == "seeker":
			roster[id].frozen = ph == "hide"
	var input := hud.controls.input
	if input.take("fire") and me.role == "seeker" and ph == "seek" and not mine.is_empty() and not _lassos.has(session.me):
		_throw(session.me, me, me.aim_transform())
	if input.take("reroll") and me.role == "hider" and ph != "over":
		if int(mine.get("rerolls", 0)) > 0:
			session.act({"type": "reroll"})
		else:
			hud.toast("No prop switches left", 1.5)
	if input.take("lock"):
		me.toggle_lock()
	if input.take("trap") and me.role == "seeker" and ph != "over":
		if ph != "seek":
			hud.toast("Traps once the seeking starts", 1.5)
		elif int(mine.get("traps", 0)) > 0:
			_set_trap(session.me, me.global_position)
			hud.toast("Trap set (%d left)" % (int(mine.get("traps", 0)) - 1), 1.4)
		else:
			hud.toast("No traps left", 1.5)
	_update_minimap()
	if _insides.is_empty():
		_insides = TestBarn.inside_nodes(self)
	var cam := get_viewport().get_camera_3d()
	if cam:
		TestBarn.cull_insides(_insides, cam.global_position)
	if input.take("decoy") and me.role == "hider" and ph != "over":
		if int(mine.get("decoys", 0)) > 0:
			_drop_decoy(session.me, me.global_transform.origin, me.prop_basis)
			hud.toast("Decoy dropped", 1.2)
		else:
			hud.toast("No decoys left", 1.5)
	# Sparks on schedule.
	while _next_burst < bursts.size() and bursts[_next_burst]["at"] <= t:
		var b: Dictionary = bursts[_next_burst]
		_next_burst += 1
		var m: Dictionary = s["members"].get(b["id"], {})
		if ph != "over" and not m.is_empty() and m["role"] == "hider" and roster.has(b["id"]):
			var who: Player = roster[b["id"]]
			var at := who.global_position + Vector3(0, Props.size(who.kind).y * 0.6, 0)
			Sparks.burst(self, at)
			for id in brains:
				if brains[id] is Bots.Seeker:
					brains[id].hear(at)
	# Hider bots hide, then leave a couple of decoys somewhere else.
	for id in brains:
		if brains[id] is Bots.Hider:
			var hb: Bots.Hider = brains[id]
			hb.think(t, float(s["hideMs"]) / 1000.0, _is_free)
			if hb.hidden and not _decoyed.has(id):
				_decoyed[id] = true
				_bot_decoys(id, hb.body)
	# Positions out.
	_send_t -= delta
	if _send_t <= 0.0:
		_send_t = SEND_EVERY
		_send_positions()
	var next_mine := HideRules.time_to_next(bursts.slice(_next_burst), session.me, t) if me.role == "hider" else INF
	hud.show_round(s, session, me, t, ph, next_mine, delta)
	_debug_t -= delta
	if _debug_t <= 0.0 and OS.has_feature("web"):
		_debug_t = 0.5
		_publish_debug(ph)
	if ph == "over" and not _shown_over:
		_shown_over = true
		hud.toast(_results(s), HideRules.RESULTS_MS / 1000.0)


func _physics_process(delta: float) -> void:
	if session == null or session.state.is_empty():
		return
	var seek := HideRules.phase(session.state, session.now_ms()) == "seek"
	var hiders := []
	for id in roster:
		if roster[id].role == "hider":
			hiders.append(roster[id])
	var suspects := _scenery.duplicate()
	for d in _decoys.values():
		if is_instance_valid(d):
			suspects.append([d, d.global_position + Vector3(0, 0.3, 0)])
	for h in hiders:
		suspects.append([h, h.global_position])
	for id in brains:
		if brains[id] is Bots.Seeker:
			brains[id].think(delta, seek, suspects, hiders, _bot_fire.bind(id))
	if seek:
		_check_springs(hiders)
		_bot_traps(delta)


## Drop a decoy for `id` (you or a bot this game runs).
func _drop_decoy(id: String, at: Vector3, b: Basis) -> void:
	var q := b.get_rotation_quaternion()
	var a := {"type": "decoy", "at": [at.x, at.y, at.z], "q": [q.x, q.y, q.z, q.w]}
	if id != session.me:
		a["as"] = id
	session.act(a)


func _bot_decoys(id: String, body: Player) -> void:
	var places := TestBarn.hiding_places(body.kind)
	var dropped := 0
	for i in range(places.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = places[i]
		places[i] = places[j]
		places[j] = tmp
	for xf in places:
		if dropped >= 2:
			break
		if xf.origin.distance_to(body.global_position) > 4.0 and _is_free(xf, body):
			_drop_decoy(id, xf.origin, xf.basis)
			dropped += 1


## Decoys come from the round state: show new ones, pop removed ones.
func _sync_decoys() -> void:
	var want := {}
	for d in session.state.get("decoys", []):
		want[str(d["id"])] = d
	for id in _decoys.keys():
		if not want.has(id):
			var body: Node3D = _decoys[id]
			Sparks.burst(self, body.global_position + Vector3(0, 0.4, 0), false)
			body.queue_free()
			_decoys.erase(id)
	for id in want:
		if _decoys.has(id):
			continue
		var d: Dictionary = want[id]
		var at: Array = d["at"]
		var q: Array = d["q"]
		var xf := Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()), Vector3(at[0], at[1], at[2]))
		var body := TestBarn.prop_body(str(d["prop"]), xf)
		body.set_meta("decoy", id)
		var mi := MeshInstance3D.new()
		mi.mesh = Props.mesh(str(d["prop"]))
		body.add_child(mi)
		add_child(body)
		_decoys[id] = body


# --- traps (owner, 2026-11-28) -------------------------------------------
# Farmers set traps at their feet (3 a round, each works once). A hider
# moving close springs one: the hider's own game notices (it knows where it
# is) and tells the rules; every farmer then sees where on the mini map.
# Only farmers see the traps themselves.

func _set_trap(id: String, at: Vector3) -> void:
	var a := {"type": "trap", "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]}
	if id != session.me:
		a["as"] = id
	session.act(a)


func _sync_traps() -> void:
	var want := {}
	var farmer := me != null and me.role == "seeker"
	for t in session.state.get("traps", []):
		want[str(t["id"])] = t
	for id in _traps.keys():
		if not want.has(id):
			_traps[id].queue_free()
			_traps.erase(id)
	for id in want:
		if not _traps.has(id):
			var at: Array = want[id]["at"]
			var node := Trap.make()
			node.position = Vector3(at[0], at[1], at[2])
			add_child(node)
			_traps[id] = node
		_traps[id].visible = farmer
	# Newly sprung traps: farmers hear about it, bots go and look.
	var springs: Array = session.state.get("springs", [])
	while _springs_seen < springs.size():
		var sp: Dictionary = springs[_springs_seen]
		_springs_seen += 1
		var at: Array = sp["at"]
		var p := Vector3(at[0], at[1], at[2])
		if farmer:
			hud.toast("A trap went off!", 2.0)
		for id in brains:
			if brains[id] is Bots.Seeker:
				brains[id].hear(p)


## Hiders this game moves (you, and hider bots on the host) spring any trap
## they move close to, once.
func _check_springs(hiders: Array) -> void:
	var traps: Array = session.state.get("traps", [])
	if traps.is_empty():
		return
	for h: Player in hiders:
		if not h.controlled or h.remote:
			continue
		if Vector2(h.velocity.x, h.velocity.z).length() < 0.5:
			continue
		for t in traps:
			var id := str(t["id"])
			if _sprung.has(id):
				continue
			var at := Vector3(t["at"][0], t["at"][1], t["at"][2])
			if Vector2(h.global_position.x - at.x, h.global_position.z - at.z).length() < HideRules.TRAP_RADIUS and absf(h.global_position.y - at.y) < 1.5:
				_sprung[id] = true
				var a := {"type": "spring", "trap": id}
				if h != me:
					a["as"] = h.id
				session.act(a)
				Sparks.burst(self, at + Vector3(0, 0.3, 0), false)
				if h == me:
					hud.toast("You sprang a trap! The farmers know where.", 2.5)


## Farmer bots set a trap now and then while they patrol.
func _bot_traps(delta: float) -> void:
	for id in brains:
		if not brains[id] is Bots.Seeker:
			continue
		var m: Dictionary = session.state["members"].get(id, {})
		if m.is_empty() or int(m.get("traps", 0)) <= 0:
			continue
		var left: float = _bot_trap_t.get(id, _rng.randf_range(10.0, 25.0)) - delta
		if left <= 0.0:
			_set_trap(id, brains[id].body.global_position)
			left = _rng.randf_range(20.0, 35.0)
		_bot_trap_t[id] = left


## The farmers' mini map: you, the other farmers, your traps, and where
## traps went off (for HideRules.PING_MS).
func _update_minimap() -> void:
	var map: Minimap = hud.minimap
	map.visible = me.role == "seeker" and not session.state.is_empty()
	if not map.visible:
		return
	map.me = me.global_position
	map.yaw = me.yaw
	map.farmers = []
	for id in roster:
		var p: Player = roster[id]
		if p != me and p.role == "seeker":
			map.farmers.append([p.global_position, p.shirt])
	map.traps = []
	for t in session.state.get("traps", []):
		map.traps.append(Vector3(t["at"][0], t["at"][1], t["at"][2]))
	map.pings = []
	var now := HideRules.elapsed(session.state, session.now_ms())
	for sp in session.state.get("springs", []):
		var age: float = (now - float(sp["t"])) / HideRules.PING_MS
		if age >= 0.0 and age < 1.0:
			map.pings.append([Vector3(sp["at"][0], sp["at"][1], sp["at"][2]), age])


func _bot_fire(brain: Bots.Seeker, _target: Node3D, aim: Vector3, id: String) -> void:
	if _lassos.has(id):
		return
	var from := brain.body.eye()
	_throw(id, brain.body, Transform3D(Basis.looking_at(aim - from), from))


## Throw a lasso for `id` (you or a bot this game runs): show it, relay it,
## and tell the rules if it caught a hider or a decoy. One out at a time;
## nothing to spend (owner, 2026-11-28).
func _throw(id: String, thrower: Player, from: Transform3D) -> void:
	var l := Lasso.throw(self, from, thrower.get_rid(), thrower)
	_lassos[id] = l
	throws[id] = int(throws.get(id, 0)) + 1
	thrower.throw_pose()
	l.hit.connect(_on_lasso_hit.bind(id))
	l.done.connect(func(): _lassos.erase(id))
	var d := -from.basis.z
	session.relay({"t": "lasso", "by": id, "o": [from.origin.x, from.origin.y, from.origin.z], "d": [d.x, d.y, d.z]})


func _on_lasso_hit(collider: Object, _point: Vector3, _normal: Vector3, by: String) -> void:
	if collider is StaticBody3D and collider.has_meta("decoy"):
		var a := {"type": "pop", "decoy": collider.get_meta("decoy")}
		if by != session.me:
			a["as"] = by
		session.act(a)
		if by == session.me:
			hud.toast("A decoy!", 1.2)
		return
	if collider is Player and collider.role == "hider" and collider.id != by:
		var a := {"type": "find", "hider": collider.id}
		if by != session.me:
			a["as"] = by
		session.act(a)
		if by == session.me:
			hud.hit_marker()


## Someone else's throw: show the rope fly (they decide what it caught).
func _remote_lasso(d: Dictionary) -> void:
	_shots_seen += 1
	var thrower: Player = roster.get(str(d.get("by", "")))
	var o: Array = d["o"]
	var dir: Array = d["d"]
	var origin := Vector3(o[0], o[1], o[2])
	var fwd := Vector3(dir[0], dir[1], dir[2])
	if thrower:
		thrower.throw_pose()
	Lasso.throw(self, Transform3D(Basis.looking_at(fwd), origin), thrower.get_rid() if thrower else RID(), thrower)


## A summary of what this game sees, for the end-to-end test
## (tests/e2e/hideseek.mjs reads window.hsDebug in each player's frame).
func _publish_debug(ph: String) -> void:
	var seen := {}
	var kinds := {}
	var roles := {}
	for id in roster:
		var p: Player = roster[id]
		seen[id] = [snappedf(p.global_position.x, 0.01), snappedf(p.global_position.y, 0.01), snappedf(p.global_position.z, 0.01)]
		kinds[id] = p.kind
		roles[id] = p.role
	var d := {"me": session.me, "host": session.is_host, "round": _round, "phase": ph, "roles": roles, "kinds": kinds,
		"seen": seen, "shotsSeen": _shots_seen, "throws": int(throws.get(session.me, 0)), "sent": _sent, "got": _got, "finds": session.state.get("finds", []).size(), "bots": brains.size(), "fps": Engine.get_frames_per_second(),
		"tris": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
	JavaScriptBridge.eval("window.hsDebug = %s" % JSON.stringify(d), true)


func _send_positions() -> void:
	if not session.in_room:
		return
	var out := []
	for id in roster:
		var p: Player = roster[id]
		if p == me or brains.has(id):
			var q := p.prop_basis.get_rotation_quaternion()
			var g := p.global_position
			out.append({"i": id, "p": [snappedf(g.x, 0.01), snappedf(g.y, 0.01), snappedf(g.z, 0.01)], "w": snappedf(p.yaw, 0.01),
				"q": [snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)], "l": p.locked})
	if not out.is_empty():
		_sent += 1
		session.relay({"t": "pos", "r": _round, "a": out})


func _on_relay(_from: String, data: Variant) -> void:
	_got += 1
	if not data is Dictionary:
		return
	match str(data.get("t", "")):
		"pos":
			if int(data.get("r", -1)) != _round:
				return
			for e in data.get("a", []):
				var p: Player = roster.get(str(e.get("i", "")))
				if p == null or not p.remote:
					continue
				var pos: Array = e["p"]
				var q: Array = e["q"]
				p.hear(Vector3(pos[0], pos[1], pos[2]), float(e["w"]), Quaternion(q[0], q[1], q[2], q[3]).normalized(), bool(e.get("l", false)))
		"lasso":
			_remote_lasso(data)


## Is `xf` a free place for `body`'s prop (nothing in the way, something
## underneath)? For hider bots.
func _is_free(xf: Transform3D, body: Player) -> bool:
	var size := Props.size(body.kind)
	if absf(xf.origin.x) > 34.0 or absf(xf.origin.z) > 34.0:
		return false
	var box := BoxShape3D.new()
	box.size = size * 0.94
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(xf.basis, xf.origin + xf.basis.y * (size.y / 2 + 0.02))
	q.collision_mask = TestBarn.LAYER_WORLD | TestBarn.LAYER_PROPS | TestBarn.LAYER_PLAYERS
	q.exclude = [body.get_rid()]
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(q, 1).is_empty():
		return false
	var down := PhysicsRayQueryParameters3D.create(xf.origin + Vector3(0, 0.1, 0), xf.origin - Vector3(0, 0.15, 0), TestBarn.LAYER_WORLD | TestBarn.LAYER_PROPS, [body.get_rid()])
	return not space.intersect_ray(down).is_empty()


func _results(s: Dictionary) -> String:
	var lines := ["Seekers win!" if s["winner"] == "seekers" else "Hiders win!"]
	var scores: Dictionary = s["scores"]
	var ids: Array = scores.keys()
	ids.sort_custom(func(a, b): return int(scores[a]) > int(scores[b]))
	for id in ids.slice(0, 5):
		lines.append("%s  %d" % [("You" if id == session.me else session.name_of(id)), int(scores[id])])
	return "\n".join(lines)


## Draw a burst and a lasso once behind the loading cover, so their
## shaders are compiled before play (racing LEARNINGS).
func _warm_up() -> void:
	var cam := me.aim_transform()
	var ahead := cam.origin - cam.basis.z * 3.0
	var l := Lasso.throw(self, cam, me.get_rid())
	l.set_physics_process(false)
	_warm_nodes = [Sparks.burst(self, ahead), l]


func _warm_up_done() -> void:
	hud.cover(false)
	for n in _warm_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_warm_nodes.clear()


func _read_query() -> Dictionary:
	var raw := ""
	if OS.has_feature("web"):
		raw = str(JavaScriptBridge.eval("location.search", true)).trim_prefix("?")
	else:
		raw = "&".join(OS.get_cmdline_user_args())
	var out := {}
	for part in raw.split("&", false):
		var kv := part.split("=", true, 1)
		out[kv[0].trim_prefix("--")] = kv[1].uri_decode() if kv.size() > 1 else ""
	return out
