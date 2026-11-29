class_name Quality
## How much the game draws (owner, 2026-11-29, after the first phone
## benchmark: smooth only with the extras cut). Two sets:
##   full   real lamps, 3D at full resolution, all the grass
##   phone  lamps that only look lit (glowing bulbs and painted pools of
##          light), 3D at 75% on high-resolution screens, half the grass
##          drawn to 20 m
## Phones get "phone" by default, computers "full"; ?quality=full|phone
## overrides. The flashlight's shadow is separate (the benchmark tries it).

static var current := "full"
static var _base_scale := -1.0


static func default_for_device() -> String:
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches || 'ontouchstart' in window", true)):
		return "phone"
	return "full"


static func pixel_ratio() -> float:
	if OS.has_feature("web"):
		return float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true))
	return 1.0


static func apply(game: Node, name: String) -> void:
	current = name
	var phone := name == "phone"
	var vp := game.get_viewport()
	if _base_scale < 0.0:
		_base_scale = vp.scaling_3d_scale
	vp.scaling_3d_scale = _base_scale * (0.75 if phone and pixel_ratio() >= 2.0 else 1.0)
	for lamp in game.get_tree().get_nodes_in_group("lamps"):
		(lamp as Node3D).visible = not phone
	for pool in game.get_tree().get_nodes_in_group("lamp_pools"):
		(pool as Node3D).visible = phone
	Meadow.thin(game, 0.5 if phone else 1.0, 20.0 if phone else Meadow.NEAR)
