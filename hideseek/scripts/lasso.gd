class_name Lasso
extends Node3D
## A thrown lasso (owner, 2026-11-28: the farmer's tool in Night at the
## Barn, instead of paintballs). The loop flies out from the farmer's hand
## along a gentle arc, the rope paying out behind it along the path it
## took, and stops at the first thing it touches. It hangs there a moment
## (cinching tight if it caught a hider) and is reeled back in. `hit`
## reports what it touched; `done` fires when it's back in the hand.
## No ammo and no cost for a miss: you just wait for the rope to come back.

signal hit(collider: Object, point: Vector3, normal: Vector3)
signal done

const SPEED := 20.0        # m/s out
const RANGE := 10.0        # rope length
const DROP := 3.0          # m/s² of droop: a gentle arc
const HOLD := 0.3          # s the loop hangs where it stopped
const CINCH := 0.55        # s it hangs when it caught someone
const REEL := 0.35         # s to reel back in
const LOOP_R := 0.4
const ROPE := Color(0.78, 0.62, 0.38)

var exclude: Array[RID] = []
var caught := false
var _hand: Node3D           # follows the thrower's hand while out
var _hand_at := Vector3.ZERO
var _vel := Vector3.ZERO
var _path: PackedVector3Array = []
var _state := "out"
var _t := 0.0
var _travelled := 0.0
var _loop: MeshInstance3D
var _rope: MeshInstance3D
var _im: ImmediateMesh
static var _mat: StandardMaterial3D
static var _loop_mesh: TorusMesh


## Throw from `from` (eye or aim transform: forward is -Z). `hand` is a node
## to keep the rope's end on (the thrower), or null for a fixed point.
static func throw(parent: Node, from: Transform3D, thrower: RID, hand: Node3D = null) -> Lasso:
	var l := Lasso.new()
	l.exclude = [thrower]
	l._hand = hand
	var start := from.origin - from.basis.z * 0.35 + from.basis.x * 0.22 - from.basis.y * 0.18
	l._hand_at = start
	l._vel = -from.basis.z * SPEED + Vector3.UP * 1.2
	l._path = PackedVector3Array([start])
	parent.add_child(l)
	return l


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = ROPE
		_mat.roughness = 0.9
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if _loop_mesh == null:
		_loop_mesh = TorusMesh.new()
		_loop_mesh.inner_radius = LOOP_R - 0.045
		_loop_mesh.outer_radius = LOOP_R
		_loop_mesh.rings = 18
		_loop_mesh.ring_segments = 5
	_loop = MeshInstance3D.new()
	_loop.mesh = _loop_mesh
	_loop.material_override = material()
	_loop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_loop)
	_im = ImmediateMesh.new()
	_rope = MeshInstance3D.new()
	_rope.mesh = _im
	_rope.material_override = material()
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rope)
	_place_loop(_path[0], _vel)


func _physics_process(delta: float) -> void:
	_t += delta
	if _hand and is_instance_valid(_hand):
		_hand_at = _hand.global_position + Vector3(0, 1.0, 0)
	match _state:
		"out":
			_vel.y -= DROP * delta
			var from: Vector3 = _path[_path.size() - 1]
			var to := from + _vel * delta
			var q := PhysicsRayQueryParameters3D.create(from, to, TestBarn.LAYER_WORLD | TestBarn.LAYER_PLAYERS | TestBarn.LAYER_PROPS, exclude)
			var h := get_world_3d().direct_space_state.intersect_ray(q)
			if h:
				_path.append(h["position"])
				var c: Object = h["collider"]
				caught = c is Player and c.role == "hider"
				hit.emit(c, h["position"], h["normal"])
				_state = "hold"
				_t = 0.0
			else:
				_path.append(to)
				_travelled += from.distance_to(to)
				if _travelled >= RANGE:
					hit.emit(null, to, Vector3.UP)
					_state = "hold"
					_t = 0.0
		"hold":
			if _t >= (CINCH if caught else HOLD):
				_state = "reel"
				_t = 0.0
		"reel":
			# Wind the path back in, end first.
			var keep := int(ceil(_path.size() * (1.0 - clampf(_t / REEL, 0.0, 1.0))))
			if keep <= 1:
				done.emit()
				queue_free()
				return
			_path.resize(keep)
	var tip: Vector3 = _path[_path.size() - 1]
	var dir := tip - (_path[_path.size() - 2] if _path.size() > 1 else _hand_at)
	_place_loop(tip, dir)
	if caught:
		_loop.scale = Vector3.ONE * lerpf(1.0, 0.45, clampf(_t / 0.15, 0.0, 1.0)) if _state == "hold" else Vector3.ONE * 0.45
	_draw_rope()


## The loop stands across the direction of travel, leading the rope.
func _place_loop(at: Vector3, dir: Vector3) -> void:
	if dir.length() < 0.001:
		dir = Vector3.FORWARD
	var f := dir.normalized()
	var side := f.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(f).normalized()
	# A TorusMesh lies flat (axis Y); tilt it to face mostly forward, a bit
	# open towards the sky like a real throw.
	var axis := (f * 0.8 + up * 0.6).normalized()
	var x := side
	var z := x.cross(axis).normalized()
	_loop.global_transform = Transform3D(Basis(x, axis, z), at + f * LOOP_R * 0.8)


## The rope: a thin ribbon from the hand along the path to the loop, drawn
## twice crossed so it reads from any side.
func _draw_rope() -> void:
	_im.clear_surfaces()
	var pts := PackedVector3Array([_hand_at])
	pts.append_array(_path)
	if pts.size() < 2:
		return
	var w := 0.04
	for across in [Vector3.UP, null]:
		_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in pts.size():
			var a: Vector3 = pts[maxi(i - 1, 0)]
			var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
			var f := (b - a).normalized() if a != b else Vector3.FORWARD
			var off: Vector3 = (across if across != null else f.cross(Vector3.UP).normalized())
			if across != null:
				off = f.cross(Vector3.RIGHT if absf(f.dot(Vector3.UP)) > 0.9 else Vector3.UP).cross(f).normalized()
			_im.surface_set_normal(Vector3.UP)
			_im.surface_add_vertex(pts[i] - off * w / 2)
			_im.surface_set_normal(Vector3.UP)
			_im.surface_add_vertex(pts[i] + off * w / 2)
		_im.surface_end()
