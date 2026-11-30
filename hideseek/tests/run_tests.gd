extends SceneTree
## Headless checks for Night at the Barn (hideseek). Run with:
##   godot --headless --path hideseek --fixed-fps 60 -s tests/run_tests.gd
## Ends with "hide and seek checks: N failures".

var failures := 0
var passes := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var watchdog := create_timer(240.0)
	watchdog.timeout.connect(func():
		print("FAIL  timed out")
		print("hide and seek checks: 1 failures")
		quit(1))
	_test_prop_pool()
	_test_rerolls()
	_test_finding()
	_test_traps_rules()
	_test_night()
	_test_insides()
	_test_no_flicker()
	_test_dealing_roles()
	_test_decoys()
	_test_rules_match_the_room()
	_test_spark_schedule()
	await _test_bale_jumps_onto_stack()
	await _test_seeker_jumps_onto_stack()
	await _test_house_ramps()
	await _test_jump_height()
	await _test_rake_leans_on_lock()
	await _test_lasso()
	await _test_lasso_stops_at_round_props()
	await _test_edge_flash()
	await _test_phone_controls_after_turning()
	await _test_traps_in_game()
	await _test_quality()
	await _test_bench()
	await _test_bots_play_a_round()
	print("\n%d passed, %d failed" % [passes, failures])
	print("hide and seek checks: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func check(ok: bool, name: String, detail := "") -> void:
	if ok:
		passes += 1
		print("  ok   ", name, "  ", detail)
	else:
		failures += 1
		print("  FAIL ", name, "  ", detail)


func _test_prop_pool() -> void:
	var pool := TestBarn.pool()
	var counts := {}
	for s in TestBarn.scenery():
		counts[s[0]] = counts.get(s[0], 0) + 1
	check(pool.all(func(k): return Props.KINDS.has(k)), "pool props all have models", str(pool))
	check(pool.all(func(k): return counts[k] >= 2), "every hider prop appears at least twice as scenery", str(counts))
	for k in ["bale", "trash_can", "tire", "chair", "rake"]:
		check(pool.has(k), "pool has the owner's idea: " + k)
	for k in pool:
		if Props.has_model(k):
			var m := Props.mesh(k)
			var aabb := m.get_aabb()
			var tri := 0
			for si in m.get_surface_count():
				tri += (m.surface_get_array_index_len(si) if m.surface_get_array_index_len(si) > 0 else m.surface_get_array_len(si)) / 3
			check(m.get_surface_count() == 1, "%s model is one surface (one draw call)" % k)
			check(tri <= 1500, "%s model is within 1,500 triangles" % k, str(tri))
			check((aabb.size - Props.size(k)).abs().x < 0.06 and absf(aabb.size.y - Props.size(k).y) < 0.06 and absf(aabb.size.z - Props.size(k).z) < 0.06, "%s model matches its collision box" % k, "%v vs %v" % [aabb.size, Props.size(k)])
			check(absf(aabb.position.y) < 0.02, "%s model stands on its origin" % k, str(aabb.position.y))
	var missing := Surfaces.TILE.keys().filter(func(n): return Surfaces.material(n).albedo_texture == null or Surfaces.material(n).normal_texture == null)
	check(missing.is_empty(), "every building and ground surface has its textures", str(missing))
	var spot_kinds := TestBarn.SPOTS.map(func(s): return s[0])
	check(spot_kinds.all(func(k): return pool.has(k)), "hiding spots only use pool props")


func _rng(seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return r


func _seeker_of(st: Dictionary) -> String:
	return HideRules.ids(st, "seeker")[0]


func _test_rerolls() -> void:
	var r := _rng(7)
	var st := HideRules.setup(["a", "b", "c", "d"], 1000.0, r)
	var h: String = st["hidersAtStart"][0]
	var first: String = st["members"][h]["prop"]
	check(HideRules.PROPS.has(first), "a hider gets a random prop from the pool", first)
	var s1: Dictionary = HideRules.action(st, h, {"type": "reroll"}, 2000.0, r)["state"]
	var s2: Dictionary = HideRules.action(s1, h, {"type": "reroll"}, 3000.0, r)["state"]
	var props := [first, s1["members"][h]["prop"], s2["members"][h]["prop"]]
	check(props[1] != props[0] and props[2] != props[1], "two rerolls, each a different prop", str(props))
	check(HideRules.action(s2, h, {"type": "reroll"}, 4000.0, r).has("error"), "a third reroll is refused")
	var seen := {}
	for i in 60:
		var x := HideRules.setup(["a", "b"], 0.0, _rng(i))
		seen[x["members"][x["hidersAtStart"][0]]["prop"]] = true
	check(seen.size() == HideRules.PROPS.size(), "random props reach every prop", str(seen.keys()))


## Always night: a dark sky, dim moonlight with no shadows, and farmers
## carry flashlights (yours casts shadows; others show a beam). Hiders
## have none and see a little more.
## Each building's inside is its own piece, drawn only when someone could
## see it (owner, 2026-11-28).
## No two visible faces of different surfaces share a plane: they flicker
## against each other on phones (owner, 2026-11-30: the barn's door frames).
## Looks at every axis-aligned box the farm is built from.
## Whether the shared part of two coplanar faces can be seen: a few points
## just in front of it are not all inside some other box (a floor under a
## sofa, a ceiling over a wall's top).
func _face_seen(a: Array, b: Array) -> bool:
	var axis: int = a[6]
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	var u0: float = maxf(a[1], b[1])
	var u1: float = minf(a[2], b[2])
	var v0: float = maxf(a[3], b[3])
	var v1: float = minf(a[4], b[4])
	for fu in [0.25, 0.5, 0.75]:
		for fv in [0.25, 0.5, 0.75]:
			var p := Vector3.ZERO
			p[axis] = float(a[8]) + int(a[7]) * 0.01
			p[u] = lerpf(u0, u1, fu)
			p[v] = lerpf(v0, v1, fv)
			if not _inside_any(p):
				return true
	return false


func _inside_any(p: Vector3) -> bool:
	for bx in Surfaces.boxes:
		var local: Vector3 = (bx[3] as Basis).inverse() * (p - (bx[2] as Vector3))
		var h: Vector3 = (bx[1] as Vector3) / 2.0
		if absf(local.x) <= h.x and absf(local.y) <= h.y and absf(local.z) <= h.z:
			return true
	return false


func _test_no_flicker() -> void:
	Surfaces.boxes.clear()
	Surfaces.recording = true
	var w := Node3D.new()
	root.add_child(w)
	TestBarn.build(w)
	Surfaces.recording = false
	w.free()
	var planes := {}            # [axis, side, plane in mm] -> faces
	for bx in Surfaces.boxes:
		var b: Basis = bx[3]
		if not b.is_equal_approx(Basis()):
			continue
		var size: Vector3 = bx[1]
		var c: Vector3 = bx[2]
		for axis in 3:
			for side in [-1, 1]:
				var plane: float = c[axis] + side * size[axis] / 2.0
				if axis == 1 and side == -1 and plane < 0.01:
					continue    # the underside on the ground: never seen
				var u := (axis + 1) % 3
				var v := (axis + 2) % 3
				var face := [bx[0], c[u] - size[u] / 2, c[u] + size[u] / 2, c[v] - size[v] / 2, c[v] + size[v] / 2, c, axis, side, plane]
				var key := "%d %d %d" % [axis, side, roundi(plane * 1000.0 / 3.0)]
				if not planes.has(key):
					planes[key] = []
				planes[key].append(face)
	var clashes := []
	for key in planes:
		var faces: Array = planes[key]
		for i in faces.size():
			for j in range(i + 1, faces.size()):
				var a: Array = faces[i]
				var b: Array = faces[j]
				if a[0] == b[0]:
					continue
				var du: float = minf(a[2], b[2]) - maxf(a[1], b[1])
				var dv: float = minf(a[4], b[4]) - maxf(a[3], b[3])
				if du > 0.01 and dv > 0.01 and du * dv > 0.002 and _face_seen(a, b):
					clashes.append("%s/%s %s at %v / %v" % [a[0], b[0], key, (a[5] as Vector3).snapped(Vector3(0.01, 0.01, 0.01)), (b[5] as Vector3).snapped(Vector3(0.01, 0.01, 0.01))])
	if OS.get_environment("HS_FLICKER") != "":
		for c in clashes:
			print("CLASH ", c)
	check(clashes.is_empty(), "no two surfaces share a plane (they'd flicker)", "%d: %s" % [clashes.size(), str(clashes.slice(0, 12))])


func _test_insides() -> void:
	var w := Node3D.new()
	root.add_child(w)
	TestBarn.build(w)
	var ins := TestBarn.inside_nodes(w)
	check(ins["barn"].size() == 2 and ins["house"].size() == 2, "the barn's and the house's insides are pieces of their own", "%d barn, %d house" % [ins["barn"].size(), ins["house"].size()])
	var at := {
		"in the house": [TestBarn.HOUSE + Vector3(0, 1.6, -3), false, true],
		"in the barn": [Vector3(0, 1.6, 0), true, false],
		"in the yard by the barn doors": [Vector3(0, 1.6, 20), true, true],
		"in the far corner": [Vector3(28, 1.6, -27), false, false],
	}
	var bad := []
	for k in at:
		var seen := TestBarn.insides_seen(at[k][0])
		if seen["barn"] != at[k][1] or seen["house"] != at[k][2]:
			bad.append("%s: %s" % [k, seen])
	check(bad.is_empty(), "inside one building the other's inside isn't drawn; far away neither is", str(bad))
	TestBarn.cull_insides(ins, TestBarn.HOUSE + Vector3(0, 1.6, -3))
	check(not ins["barn"][0].visible and ins["house"][0].visible, "and the pieces follow")
	w.free()


func _test_night() -> void:
	var w := Node3D.new()
	root.add_child(w)
	TestBarn.environment(w)
	var moon: DirectionalLight3D = w.find_children("*", "DirectionalLight3D", true, false)[0]
	var env: Environment = (w.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	check(TestBarn.night and moon.light_energy < 0.4 and not moon.shadow_enabled and env.ambient_light_energy < 0.2, "it's night: dim moonlight, no sun shadows, a dark sky",
		"moon %.2f ambient %.2f" % [moon.light_energy, env.ambient_light_energy])
	check(w.find_child("Stars", true, false) != null, "with stars and a moon")
	TestBarn.night_vision(true)
	var hider_sees := env.ambient_light_energy
	TestBarn.night_vision(false)
	check(hider_sees > env.ambient_light_energy, "hiders see a little more than farmers")
	var me := Player.new()
	me.has_camera = true
	me.role = "seeker"
	w.add_child(me)
	var torch: SpotLight3D = me.camera.find_children("*", "SpotLight3D", true, false)[0] if me.camera.find_children("*", "SpotLight3D", true, false).size() else null
	check(torch != null and torch.shadow_enabled, "your flashlight follows your look and casts shadows")
	var other := Player.new()
	other.role = "seeker"
	w.add_child(other)
	check(other.find_children("*", "SpotLight3D", true, false).size() == 1 and other._beam != null, "other farmers carry a flashlight with a visible beam")
	check(other._torch.get_parent() == other._farmhand.torch_mount and other._farmhand.holding_torch, "the light comes from the flashlight in their hand")
	check(me._held != null and me._held.get_parent() == me.camera, "you see the flashlight you hold")
	other.set_role("hider", "crate")
	check(other.find_children("*", "SpotLight3D", true, false).is_empty() or not is_instance_valid(other._torch), "hiders carry none")
	w.free()


## Farmers set three traps in the seek phase; a hider springs each once and
## it's recorded where, for the mini map. A found hider gets traps.
func _test_traps_rules() -> void:
	var r := _rng(5)
	var st := HideRules.setup(["a", "b", "c", "d"], 1000.0, r)
	var seek := 1000.0 + HideRules.HIDE_MS + 1.0
	var sk := _seeker_of(st)
	var h: String = st["hidersAtStart"][0]
	check(HideRules.action(st, sk, {"type": "trap", "at": [1, 0, 2]}, 2000.0, r).has("error"), "no traps in the hide phase")
	for i in HideRules.TRAPS:
		st = HideRules.action(st, sk, {"type": "trap", "at": [i, 0, 2]}, seek + i, r)["state"]
	check(HideRules.action(st, sk, {"type": "trap", "at": [9, 0, 2]}, seek + 5, r).has("error") and st["traps"].size() == HideRules.TRAPS, "three traps a farmer, then no more")
	var tid: String = st["traps"][1]["id"]
	st = HideRules.action(st, h, {"type": "spring", "trap": tid}, seek + 10, r)["state"]
	check(st["traps"].size() == HideRules.TRAPS - 1 and st["springs"].size() == 1 and st["springs"][0]["at"] == [1, 0, 2], "a hider springs a trap once; it's recorded where")
	check(HideRules.action(st, h, {"type": "spring", "trap": tid}, seek + 11, r).has("error"), "a sprung trap is used up")
	st = HideRules.action(st, sk, {"type": "find", "hider": h}, seek + 20, r)["state"]
	check(int(st["members"][h]["traps"]) == HideRules.TRAPS, "a found hider gets traps of their own")


func _test_finding() -> void:
	var r := _rng(5)
	var st := HideRules.setup(["a", "b", "c", "d"], 1000.0, r)
	var seek := 1000.0 + HideRules.HIDE_MS + 1.0
	var sk := _seeker_of(st)
	var h: String = st["hidersAtStart"][0]
	check(not st["members"][sk].has("ammo"), "farmers have no ammo to run out of (the lasso)")
	check(HideRules.action(st, sk, {"type": "find", "hider": h}, 2000.0, r).has("error"), "no catching in the hide phase")
	st = HideRules.action(st, sk, {"type": "find", "hider": h}, seek + 10, r)["state"]
	check(st["members"][h]["role"] == "seeker", "a caught hider joins the farmers")
	check(HideRules.action(st, sk, {"type": "find", "hider": h}, seek + 20, r).has("error"), "a found hider can't be found twice")
	var other: String = st["hidersAtStart"][1]
	st = HideRules.action(st, "a" if sk != "a" else "b", {"type": "find", "hider": other, "as": sk}, seek + 30, r)["state"]
	check(st["members"][other]["role"] == "seeker", "a player can act for a bot ('as')")
	for x in HideRules.ids(st, "hider"):
		st = HideRules.action(st, sk, {"type": "find", "hider": x}, seek + 40, r)["state"]
	check(st["winner"] == "seekers" and int(st["scores"][sk]) >= 6, "seekers win when all are found", str(st["scores"]))
	var next := HideRules.tick(st, seek + 40 + HideRules.RESULTS_MS, r)
	check(int(next["round"]) == 2 and next["winner"] == null and next["scores"] == st["scores"], "then a new round deals again, scores kept")
	var t2 := HideRules.setup(["a", "b"], 0.0, _rng(3))
	check(HideRules.tick(t2, HideRules.HIDE_MS + HideRules.SEEK_MS, r)["winner"] == "hiders", "hiders win when time runs out")


func _test_decoys() -> void:
	var r := _rng(5)
	var st := HideRules.setup(["a", "b", "c", "d"], 1000.0, r)
	var h: String = st["hidersAtStart"][0]
	var sk := _seeker_of(st)
	for i in HideRules.DECOYS:
		st = HideRules.action(st, h, {"type": "decoy", "at": [i, 0, 1], "q": [0, 0, 0, 1]}, 2000.0, r)["state"]
	check(st["decoys"].size() == 3 and st["decoys"].all(func(d): return d["prop"] == st["members"][h]["prop"]), "a hider drops three decoys of their prop")
	check(HideRules.action(st, h, {"type": "decoy", "at": [0, 0, 0], "q": [0, 0, 0, 1]}, 2000.0, r).has("error"), "and no more")
	var seek := 1000.0 + HideRules.HIDE_MS + 1.0
	st = HideRules.action(st, sk, {"type": "pop", "decoy": st["decoys"][0]["id"]}, seek, r)["state"]
	check(st["decoys"].size() == 2, "a farmer lassoing a decoy pops it")


func _test_dealing_roles() -> void:
	var counts := []
	for n in range(2, 11):
		counts.append(HideRules.seeker_count(n))
	check(counts == [1, 1, 1, 2, 2, 2, 3, 3, 3], "seekers for 2 to 10 players", str(counts))
	var seen := {}
	for i in 200:
		var st := HideRules.setup(["me", "bot1", "bot2", "bot3"], 0.0, _rng(i))
		var s := HideRules.ids(st, "seeker")
		seen[s[0]] = seen.get(s[0], 0) + 1
	check(seen.size() == 4 and seen.values().all(func(v): return v > 30), "every player can be dealt seeker, about evenly", str(seen))


## The game's rules must match the room's (lib/games/hideseek/rules.ts).
func _test_rules_match_the_room() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../lib/games/hideseek/rules.ts")
	var ts := FileAccess.get_file_as_string(path)
	if ts == "":
		check(true, "rules.ts not found here; skipped")
		return
	var num := func(name: String) -> float:
		var re := RegEx.create_from_string("export const %s = ([0-9_.]+)" % name)
		var m := re.search(ts)
		return float(m.get_string(1).replace("_", "")) if m else -1.0
	var pairs := {"DECOYS": HideRules.DECOYS, "HIDE_MS": HideRules.HIDE_MS, "SEEK_MS": HideRules.SEEK_MS, "RESULTS_MS": HideRules.RESULTS_MS,
		"REROLLS": HideRules.REROLLS, "TRAPS": HideRules.TRAPS, "TRAP_RADIUS": HideRules.TRAP_RADIUS, "PING_MS": HideRules.PING_MS}
	var bad := []
	for k in pairs:
		if num.call(k) != float(pairs[k]):
			bad.append("%s %s vs %s" % [k, num.call(k), pairs[k]])
	check(bad.is_empty(), "the game's numbers match the room's rules", str(bad))
	var props := RegEx.create_from_string("export const PROPS = \\[([^\\]]*)\\]").search(ts)
	var list := Array(props.get_string(1).replace("'", "").replace(" ", "").split(",")) if props else []
	check(list == HideRules.PROPS, "same props, same order", str(list))


func _test_spark_schedule() -> void:
	var st := HideRules.setup(["a", "b", "c", "d"], 0.0, _rng(3))
	var starts := HideRules.cycle_starts(HideRules.SEEK_MS / 1000.0)
	check(starts == [25.0, 50.0, 75.0, 100.0, 125.0, 140.0, 155.0, 170.0], "every 25 s, then every 15 s in the last minute", str(starts))
	var bl := HideRules.bursts(st)
	var n: int = st["hidersAtStart"].size()
	check(bl.size() == starts.size() * n, "each cycle sparks every hider once", str(bl.size()))
	var one_at_a_time := true
	for i in range(1, bl.size()):
		if bl[i]["at"] - bl[i - 1]["at"] < HideRules.SPARK_GAP - 0.001:
			one_at_a_time = false
	check(one_at_a_time, "hiders spark one at a time, a second apart")
	var orders := {}
	for c in starts.size():
		orders[str(bl.slice(c * n, c * n + n).map(func(b): return b["id"]))] = true
	check(orders.size() > 1, "the order changes between cycles", str(orders.size()))
	var copy := st.duplicate(true)
	copy["seed"] = float(st["seed"])      # as it arrives from the room (JSON)
	copy["hidersAtStart"].reverse()
	check(str(HideRules.bursts(copy)) == str(bl), "every phone works out the same schedule")


## A world with a floor and a double stack of bales at the origin.
func _world() -> Node3D:
	var w := Node3D.new()
	root.add_child(w)
	var floor := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	cs.position.y = -0.5
	floor.add_child(cs)
	w.add_child(floor)
	w.add_child(TestBarn.prop_body("bale", Transform3D(Basis(), Vector3.ZERO)))
	w.add_child(TestBarn.prop_body("bale", Transform3D(Basis(), Vector3(0, 0.5, 0))))
	var wall := StaticBody3D.new()
	var wcs := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(0.3, 4, 6)
	wcs.shape = wb
	wcs.position = Vector3(6, 2, 0)
	wall.add_child(wcs)
	w.add_child(wall)
	return w


func _player(w: Node3D, r: String, kind: String, at: Vector3) -> Player:
	var p := Player.new()
	p.controlled = true
	p.role = r
	p.kind = kind
	p.position = at
	w.add_child(p)
	return p


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## The owner's example: a bale hider jumps up onto two stacked bales.
func _test_bale_jumps_onto_stack() -> void:
	var w := _world()
	var p := _player(w, "hider", "bale", Vector3(0, 0, 1.3))
	await _frames(20)
	p.input.move = Vector2(0, 1)          # forward is -Z, towards the stack
	p.input.jump = true
	for i in 60:                          # let go of forward once over it
		await physics_frame
		if p.global_position.z < 0.05:
			p.input.move = Vector2.ZERO
	await _frames(40)
	check(p.global_position.y > 0.95 and p.global_position.y < 1.1 and absf(p.global_position.z) < 0.5, "a bale hider jumps onto a double stack of bales", "at %v" % p.global_position)
	w.free()


## Walking into the farmhouse needs no jump (owner, 2026-11-28): up the
## porch ramp and in the front door, and in at the back door, for a farmer
## and for a hider shaped like a crate.
func _test_house_ramps() -> void:
	var bad := []
	var hx: float = TestBarn.HOUSE.x
	var hw: float = TestBarn.HOUSE_HALF.x
	for walk in [["front", Vector3(hx + hw + 5.0, 0.05, TestBarn.HOUSE.z + TestBarn.FRONT_DOOR), PI / 2, -1.0],
			["back", Vector3(hx - hw - 3.0, 0.05, TestBarn.HOUSE.z + TestBarn.BACK_DOOR), -PI / 2, 1.0]]:
		for who in [["seeker", ""], ["hider", "crate"]]:
			var w := Node3D.new()
			root.add_child(w)
			TestBarn.build(w)
			var p := Player.new()
			p.controlled = true
			p.role = who[0]
			p.kind = who[1]
			p.yaw = walk[2]
			p.position = walk[1]
			w.add_child(p)
			await _frames(10)
			p.input.move = Vector2(0, 1)
			await _frames(150)
			var inside: bool = (p.global_position.x - hx) * walk[3] > -hw + 1.0
			if not (inside and p.global_position.y > 0.25):
				bad.append("%s %s stuck at %v" % [walk[0], who[0], p.global_position.snapped(Vector3(0.01, 0.01, 0.01))])
			w.free()
	check(bad.is_empty(), "farmers and hiders walk into the farmhouse by both doors without jumping", str(bad))


func _test_seeker_jumps_onto_stack() -> void:
	var w := _world()
	var p := _player(w, "seeker", "", Vector3(0, 0, 2.0))
	await _frames(20)
	p.input.move = Vector2(0, 1)
	p.input.jump = true
	for i in 60:
		await physics_frame
		if p.global_position.z < 0.05:
			p.input.move = Vector2.ZERO
	await _frames(40)
	check(p.global_position.y > 0.95, "a seeker can climb the same stack", "at %v" % p.global_position)
	w.free()


func _test_jump_height() -> void:
	var w := _world()
	var p := _player(w, "hider", "bucket", Vector3(-4, 0, -4))
	await _frames(20)
	var base := p.global_position.y
	p.input.jump = true
	var peak := base
	for i in 70:
		await physics_frame
		peak = maxf(peak, p.global_position.y)
	check(absf(peak - base - HideRules.JUMP_HEIGHT) < 0.1, "jump is about %.1f m" % HideRules.JUMP_HEIGHT, "%.2f m" % (peak - base))
	check(p.is_on_floor(), "and lands again")
	w.free()


func _test_rake_leans_on_lock() -> void:
	var w := _world()
	var p := _player(w, "hider", "rake", Vector3(5.4, 0, 0))
	await _frames(20)
	p.toggle_lock()
	var tilt := p.prop_basis.y.angle_to(Vector3.UP)
	check(p.locked and tilt > 0.15, "a rake hider leans against the wall when locked", "tilt %.2f rad" % tilt)
	check(p.prop_basis.y.x > 0.0, "towards the wall")
	p.toggle_lock()
	check(p.prop_basis.y.angle_to(Vector3.UP) < 0.01, "and stands up when unlocked")
	w.free()


## The lasso flies out, stops at the first thing it touches (a hider, a
## scenery prop) and reels back in; with nothing in reach it stops at the
## end of the rope.
func _test_lasso() -> void:
	var w := _world()
	var h := Player.new()
	h.role = "hider"
	h.kind = "crate"
	w.add_child(h)
	h.place(Transform3D(Basis(), Vector3(0, 0, -6)))
	var got := []
	var back := []
	var l := Lasso.throw(w, Transform3D(Basis(), Vector3(0, 0.6, -2)), RID())
	l.hit.connect(func(c, _p, _n): got.append(c))
	l.done.connect(func(): back.append(1))
	var l2 := Lasso.throw(w, Transform3D(Basis(), Vector3(0, 0.6, 3)), RID())
	l2.hit.connect(func(c, _p, _n): got.append(c))
	await _frames(30)
	check(got.size() == 2, "both lassos stop at something", str(got.size()))
	check(got.has(h) and l.caught, "the lasso catches a hider")
	check(got.any(func(c): return c is StaticBody3D and c.get_meta("prop", "") == "bale"), "and stops at a scenery prop")
	await _frames(90)
	check(back.size() == 1 and not is_instance_valid(l), "then reels back in", str(back.size()))
	var far := []
	var l3 := Lasso.throw(w, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 1.5, 10)), RID())
	l3.hit.connect(func(c, _p, _n): far.append(c))
	await _frames(60)
	check(far.size() == 1 and far[0] == null, "with nothing in reach it stops at the rope's end", str(far))
	w.free()


## The loop must stop on round props' surfaces (their shapes match their
## models), not at the corners of a box around them.
func _test_lasso_stops_at_round_props() -> void:
	var bad := []
	for kind in Props.ROUND:
		var w := Node3D.new()
		root.add_child(w)
		w.add_child(TestBarn.prop_body(kind, Transform3D()))
		var r: float = Props.ROUND[kind]
		var mesh_r := Props.mesh(kind).get_aabb().size.x / 2
		if absf(mesh_r - r) > 0.03:
			bad.append("%s shape r %.2f vs model %.2f" % [kind, r, mesh_r])
		var h := Props.size(kind).y
		var got := []
		var from := Vector3(2, h * 0.5, 2)
		var l := Lasso.throw(w, Transform3D(Basis.looking_at(Vector3(0, h * 0.5, 0) - from), from), RID())
		l._path = PackedVector3Array([from])
		l._vel = (Vector3(0, h * 0.5, 0) - from).normalized() * Lasso.SPEED
		l.hit.connect(func(_c, p, _n): got.append(p))
		for i in 20:
			await physics_frame
		if got.is_empty():
			bad.append(kind + " not hit")
		else:
			var p: Vector3 = got[0]
			var d := Vector2(p.x, p.z).length()
			if absf(d - r) > 0.05:
				bad.append("%s hit %.2f from the middle, surface at %.2f" % [kind, d, r])
		w.free()
	check(bad.is_empty(), "the lasso stops on round props' surfaces (trash can, bucket, tire)", str(bad))


func _test_edge_flash() -> void:
	var hud := Hud.new()
	root.add_child(hud)
	var ses := Session.new()
	root.add_child(ses)
	ses.start(false, 1)
	await process_frame
	var p := Player.new()
	p.role = "hider"
	p.kind = "bucket"
	root.add_child(p)
	var st := ses.state
	hud.show_round(st, ses, p, 60.0, "seek", 8.0, 0.05)
	check(hud.edge_strength() == 0.0, "no flash long before your burst")
	var peak := 0.0
	for i in 40:
		hud.show_round(st, ses, p, 60.0, "seek", 4.0 - i * 0.1, 0.05)
		peak = maxf(peak, hud.edge_strength())
	check(peak > 0.5, "edges flash in the 5 s before your burst", "peak %.2f" % peak)
	hud.free()
	ses.free()
	p.free()


## The phone controls were laid out for an upright screen and stayed below
## the bottom after the phone was turned sideways. Turn it; all must show.
func _test_phone_controls_after_turning() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 1560)          # upright
	root.add_child(vp)
	var c := Controls.new()
	c.touching = true
	vp.add_child(c)
	c.set_role("hider")
	await process_frame
	vp.size = Vector2i(1560, 720)          # sideways
	await process_frame
	await process_frame
	var rect := Rect2(Vector2.ZERO, Vector2(vp.size))
	var out := []
	for name in c._buttons:
		var b: Dictionary = c._buttons[name]
		if not rect.grow(-4).has_point(b["at"] + Vector2(b["r"], b["r"])) or not rect.has_point(b["at"] - Vector2(b["r"], b["r"])):
			out.append(name)
	if not rect.has_point(c._stick_home + Vector2(0, Controls.STICK)):
		out.append("stick")
	check(out.is_empty(), "after turning the phone, the stick and every button are on screen", str(out))
	check(c._buttons.has("decoy") and c._buttons.has("reroll") and c._buttons.has("lock"), "hiders get Switch prop, Lock and Decoy")
	check(c._buttons["reroll"]["at"].x > vp.size.x * 0.75, "buttons sit at the right edge", str(c._buttons["reroll"]["at"]))
	var edge := 120.0
	check(c._stick_home.x - Controls.STICK > edge * 0.8 and vp.size.y - (c._stick_home.y + Controls.STICK) > edge * 0.8,
		"the stick rests clear of the left and bottom edges (iPhone system swipes)", str(c._stick_home))
	# Safari's delayed fake mouse clicks after a tap must not grab the stick;
	# a stick left "held" by a lost finger is taken over by the next thumb.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = c._stick_home
	click.pressed = true
	c._input(click)
	check(c._stick_finger < 0, "a stray mouse click on a phone doesn't grab the stick")
	var t1 := InputEventScreenTouch.new()
	t1.index = 0
	t1.pressed = true
	t1.position = c._stick_home
	c._input(t1)                           # its release never arrives
	var t2 := InputEventScreenTouch.new()
	t2.index = 1
	t2.pressed = true
	t2.position = c._stick_home + Vector2(10, 0)
	c._input(t2)
	var d := InputEventScreenDrag.new()
	d.index = 1
	d.position = t2.position + Vector2(0, -60)
	c._input(d)
	c._process(0.016)
	check(c._stick_finger == 1 and c.input.move.y > 0.5, "a new thumb takes over a stick left held", "finger %d move %v" % [c._stick_finger, c.input.move])
	c.set_role("seeker")
	check(c._buttons.has("fire") and c._buttons["fire"]["label"] == "Lasso", "farmers get Lasso")
	vp.free()


## A whole practice round, played headless at full speed: you hide (and
## stay put), a seeker bot hunts, three... hider bots take free spots.
## Traps in the real game loop: a farmer bot sets one; the hider (you)
## can't see it, walks over it and springs it; it's used up and recorded.
## A farmer's mini map shows the sprung trap; a hider has no mini map.
func _test_traps_in_game() -> void:
	OS.set_environment("HS_TEST", "1")
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.set("_query", {})
	root.add_child(game)
	game.call("_force_role", "hider")
	game.session.state["hideMs"] = 500.0
	game.session.state["hidersAtStart"] = game.session.state["seats"].filter(func(x): return game.session.state["members"][x]["role"] == "hider")
	await process_frame
	game.call("_new_round")
	for i in 60:
		await physics_frame
	var farmer := ""
	for id in game.brains:
		if game.brains[id] is Bots.Seeker:
			farmer = id
	var me: Player = game.me
	var ahead := me.global_position + Basis(Vector3.UP, me.yaw) * Vector3(0, 0, -1.6)
	game.call("_set_trap", farmer, ahead)
	await process_frame
	var traps: Array = game.session.state["traps"]
	var node: Node3D = game._traps.values()[0] if game._traps.size() else null
	check(traps.size() == 1 and node != null and not node.visible, "a farmer sets a trap; hiders can't see it", str(traps.size()))
	check(not game.hud.minimap.visible, "hiders have no mini map")
	var stick: PlayerInput = game.hud.controls.input     # the game reads your input from here
	for i in 90:
		stick.move = Vector2(0, 1)
		await physics_frame
	stick.move = Vector2.ZERO
	var springs: Array = game.session.state["springs"]
	check(springs.size() == 1 and game.session.state["traps"].is_empty(), "walking over it springs it, once, and it's used up", "springs %d traps %d" % [springs.size(), game.session.state["traps"].size()])
	game.queue_free()
	await process_frame
	var g2: Node3D = load("res://scenes/main.tscn").instantiate()
	g2.set("_query", {})
	root.add_child(g2)
	g2.call("_force_role", "seeker")
	await process_frame
	g2.call("_new_round")
	await process_frame
	var now := HideRules.elapsed(g2.session.state, g2.session.now_ms())
	g2.session.state["springs"] = [{"trap": "x", "hider": "y", "at": [3.0, 0.0, 20.0], "t": now}]
	g2.call("_update_minimap")
	var map: Minimap = g2.hud.minimap
	check(map.visible and map.pings.size() == 1 and map.at(Vector3(3, 0, 20)).y > map.side * 0.75, "a farmer's mini map shows where a trap went off", "visible %s pings %d" % [map.visible, map.pings.size()])
	g2.queue_free()
	await process_frame


## The phone benchmark runs the route once per setting, twice in mirrored
## order after a warm-up, keeps you on the route and ends with one line per
## pass and an average per setting (it runs fast here).
## The phone set swaps real lamps for painted pools of light and thins the
## grass; the full set puts them back.
func _test_quality() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.set("_query", {"quality": "phone", "lamps": "on", "grass": "on"})
	root.add_child(game)
	await process_frame
	var lamps := get_nodes_in_group("lamps")
	var pools := get_nodes_in_group("lamp_pools")
	var mm: MultiMesh = (game.find_child("GrassTufts", true, false).get_child(0).get_child(0) as MultiMeshInstance3D).multimesh
	check(lamps.size() >= 6 and lamps.size() == pools.size(), "every lamp has a painted pool of light", "%d lamps, %d pools" % [lamps.size(), pools.size()])
	check(lamps.all(func(l): return not l.visible) and pools.all(func(p): return p.visible), "the phone set uses the pools, not real lights")
	check(mm.visible_instance_count > 0 and mm.visible_instance_count <= ceili(mm.instance_count * 0.5), "and half the grass", "%d of %d" % [mm.visible_instance_count, mm.instance_count])
	Quality.apply(game, "full")
	check(lamps.all(func(l): return l.visible) and pools.all(func(p): return not p.visible) and mm.visible_instance_count == -1, "the full set puts it all back")
	game.queue_free()
	await process_frame


func _test_bench() -> void:
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.set("_query", {"bench": "", "bots": "3"})
	root.add_child(game)
	var bench: FarmBench = null
	for i in 30:
		await process_frame
		bench = game.get("_bench")
		if bench and bench.me:
			break
	check(bench != null and bench.me != null and bench.me.role == "seeker", "?bench makes you the farmer and starts the run")
	if bench == null:
		game.queue_free()
		return
	bench.speed = 120.0
	var far := 0.0
	for i in 4000:
		await physics_frame
		if bench.done:
			break
		# (Not right as a pass ends and the route starts again.)
		if i % 10 == 0 and bench.me and bench._along > 10.0 and bench._along < bench._route_len - 10.0:
			far = maxf(far, bench.me.global_position.distance_to(bench._point_at(bench._along)))
	var lines := bench.report.split("\n")
	check(bench.done and bench._results.size() == FarmBench.SETTINGS.size() * 2, "the run covers every setting twice", "%d passes" % bench._results.size())
	check(bench.report.begins_with("nb-bench build=") and lines.size() == 3 + FarmBench.SETTINGS.size() * 3, "and reports the build, every pass and each setting's average", str(lines.size()))
	check(not bench.report.contains("INVALID"), "a run nobody interrupts counts", bench.report.split("\n")[0])
	check(far < 3.0, "you stay on the route", "%.2f m off (it moves 2 m a frame here)" % far)
	check(bench._results.slice(0, FarmBench.SETTINGS.size()).map(func(r): return r[0]) == FarmBench.SETTINGS, "settings in order, then mirrored")
	game.queue_free()
	await process_frame


func _test_bots_play_a_round() -> void:
	OS.set_environment("HS_TEST", "1")
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	game.set("_query", {})
	root.add_child(game)
	game.call("_force_role", "hider")
	game.session.state["hideMs"] = 3000.0
	game.session.state["hidersAtStart"] = game.session.state["seats"].filter(func(x): return game.session.state["members"][x]["role"] == "hider")
	await process_frame
	game.call("_new_round")
	var seeker_id := ""
	for id in game.brains:
		if game.brains[id] is Bots.Seeker:
			seeker_id = id
	check(seeker_id != "", "practice as a hider has a seeker bot")
	var bot: Player = game.roster.get(seeker_id)
	var start := bot.global_position if bot else Vector3.ZERO
	# Hide phase: the hider bots take free spots.
	for i in 60 * 5:
		await physics_frame
	var placed := 0
	for id in game.brains:
		if game.brains[id] is Bots.Hider and game.brains[id].hidden:
			placed += 1
	check(placed == 2, "hider bots take their spots during the hide phase", str(placed))
	check(game.session.state["decoys"].size() >= 2, "and leave decoys elsewhere", str(game.session.state["decoys"].size()))
	var travelled := 0.0
	var last := bot.global_position
	var found_at := -1.0
	for i in 60 * 150:
		await physics_frame
		if is_instance_valid(bot):
			travelled += bot.global_position.distance_to(last)
			last = bot.global_position
		if game.session.state["finds"].size() > 0 and found_at < 0.0:
			found_at = i / 60.0
			break
	var st: Dictionary = game.session.state
	var shots: int = int(game.throws.get(seeker_id, 0))
	check(travelled > 15.0, "the seeker bot walks the farm", "%.0f m" % travelled)
	check(shots >= 1, "and throws its lasso at things", "%d throws" % shots)
	check(found_at > 0.0, "and finds a hider within the round", "after %.0f s" % found_at)
	# Grass: tufts across the lawn, none indoors or on the driveway, the
	# long ones against the walls.
	var grass: Array = Meadow.plan()["xforms"]
	var indoors := 0
	var long_by_barn := 0
	for t: Transform3D in grass:
		var p := t.origin
		if (absf(p.x) < 8.0 and absf(p.z) < 12.0) or (absf(p.x) < 1.4 and p.z > 17.0 and p.z < 33.0) or (p.x > -24.0 and p.x < -16.0 and p.z > -1.5 and p.z < 9.5):
			indoors += 1
		if t.basis.get_scale().y > 1.4 and absf(p.x) > 8.1 and absf(p.x) < 9.2 and absf(p.z) < 11.0:
			long_by_barn += 1
	check(game.find_child("GrassTufts", true, false) != null and grass.size() > 4000 and grass.size() < 16000, "grass tufts grow over the lawn", str(grass.size()))
	check(indoors == 0, "but not in the barn, the house or on the driveway", str(indoors))
	check(long_by_barn > 35, "and grow long against the barn walls", str(long_by_barn))
	# The edges: walls above fence height on every side, and room to walk
	# right up to them.
	var space := game.get_world_3d().direct_space_state
	var closed := []
	for ray in [[Vector3(0, 3.5, 20), Vector3(0, 3.5, 60)], [Vector3(5, 3.5, -20), Vector3(5, 3.5, -60)], [Vector3(20, 3.5, 0), Vector3(60, 3.5, 0)], [Vector3(-27, 3.5, -20), Vector3(-60, 3.5, -20)], [Vector3(0, 0.5, 20), Vector3(0, 0.5, 60)]]:
		var q := PhysicsRayQueryParameters3D.create(ray[0], ray[1], TestBarn.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		closed.append(hit.has("position") and hit["position"].distance_to(ray[0]) < 13.0)
	check(not closed.has(false), "the farm is walled in on all four sides, gate included", str(closed))
	var nav: NavigationRegion3D = game.get_node_or_null("Nav")
	if nav:
		var map := nav.get_navigation_map()
		var house := TestBarn.HOUSE
		var gate := NavigationServer3D.map_get_path(map, Vector3(0, 0, 18), Vector3(0, 0, 29.5), true)
		check(gate.size() > 1 and gate[gate.size() - 1].distance_to(Vector3(0, 0, 29.5)) < 0.8, "bots can walk the driveway down to the gate", str(gate[gate.size() - 1]) if gate.size() else "no path")
		var rooms := {"by the fire": Vector3(0.5, 0.3, -4.0), "the kitchen": Vector3(-3.2, 0.3, 0.5), "the back bedroom": Vector3(-2.0, 0.3, 4.3), "the front bedroom": Vector3(2.2, 0.3, 3.6)}
		var missed := []
		for room in rooms:
			var to: Vector3 = house + rooms[room]
			var path := NavigationServer3D.map_get_path(map, Vector3(0, 0, 18), to, true)
			if path.size() < 2 or path[path.size() - 1].distance_to(to) > 0.6:
				missed.append(room)
		check(missed.is_empty(), "bots can walk from the yard into every part of the farmhouse", str(missed))
		var path := NavigationServer3D.map_get_path(nav.get_navigation_map(), Vector3(0, 0, 18), Vector3(-2, TestBarn.LOFT_Y, 8), true)
		check(path.size() > 1 and path[path.size() - 1].y > TestBarn.LOFT_Y - 0.4, "bots can walk from the yard up to the loft", str(path[path.size() - 1]) if path.size() else "no path")
	game.free()
