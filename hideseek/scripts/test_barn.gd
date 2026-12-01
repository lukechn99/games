class_name TestBarn
extends RefCounted
## H0's test barn (design doc 16): a barn you can walk into, a hayloft
## up a ramp, stalls, and the yard by the doors, dressed with every prop in
## the pool. Scenery copies of each prop are one MultiMesh (one draw call
## per kind) with a solid box each, so the lasso stops at them.

const LAYER_WORLD := 1
const LAYER_PLAYERS := 2
const LAYER_PROPS := 4


const LOFT_Y := 3.0

## The barn's inside has four areas (owner, 2026-11-25): horse stalls down
## the west side, a tool corner and a tractor bay under the loft, and a hay
## corner in the south-east, so it isn't one big room.
const STALL_FRONT := -4.4                     # stall fronts face the aisle here
const STALL_EDGES := [-11.85, -8.4, -4.95, -1.5, 1.95]
const TRACTOR := Vector3(4.0, 0.0, 8.0)       # parked facing the north door

## [kind, position, yaw] for props standing on something.
const STANDING := [
	# Loft bales.
	["bale", Vector3(-6.0, LOFT_Y, 6.0), 0.0], ["bale", Vector3(-6.0, LOFT_Y + 0.5, 6.0), 0.0],
	["bale", Vector3(-4.9, LOFT_Y, 6.0), 0.0], ["bale", Vector3(-6.0, LOFT_Y, 7.1), 0.0],
	["bale", Vector3(-4.9, LOFT_Y, 7.1), 0.0], ["bale", Vector3(-4.9, LOFT_Y + 0.5, 7.1), 0.0],
	["bale", Vector3(-6.0, LOFT_Y + 0.5, 7.1), 0.0], ["bale", Vector3(-6.0, LOFT_Y + 1.0, 7.1), 0.0],
	["bale", Vector3(-2.5, LOFT_Y, 10.8), PI / 2], ["bale", Vector3(-2.5, LOFT_Y + 0.5, 10.8), PI / 2],
	# Loose bales in the hay corner and the aisle (the stacked steps are added in scenery()).
	["bale", Vector3(2.9, 0.0, -8.3), 0.4], ["bale", Vector3(5.3, 0.0, -8.5), -0.15], ["bale", Vector3(-1.0, 0.0, 6.0), 0.3],
	# Trash cans by the doors, inside and out, and in the tool corner.
	["trash_can", Vector3(2.8, 0.0, 11.2), 0.0], ["trash_can", Vector3(3.5, 0.0, 11.2), 0.4],
	["trash_can", Vector3(-3.0, 0.0, 12.9), 0.0], ["trash_can", Vector3(3.0, 0.0, -12.9), 1.0],
	["trash_can", Vector3(-4.0, 0.0, 5.2), 0.2],
	# Tires stacked in the tractor bay, two in the yard.
	["tire", Vector3(6.9, 0.0, 10.9), 0.0], ["tire", Vector3(6.9, 0.2, 10.9), 0.5], ["tire", Vector3(6.9, 0.4, 10.9), 1.1],
	["tire", Vector3(6.9, 0.0, 9.9), 0.0], ["tire", Vector3(4.0, 0.0, 14.0), 0.0], ["tire", Vector3(4.9, 0.0, 14.4), 0.0],
	# Chairs: one at the workbench.
	["chair", Vector3(-2.6, 0.0, -10.6), 0.3], ["chair", Vector3(3.0, 0.0, 2.0), -2.2],
	["chair", Vector3(2.0, LOFT_Y, 10.4), PI], ["chair", Vector3(-1.5, 0.0, 14.0), 2.6],
	["chair", Vector3(-6.4, 0.0, 6.4), -PI / 2],
	# Crates on the tool corner's shelves and by the south door.
	["crate", Vector3(-6.9, 0.14, 11.55), 0.0], ["crate", Vector3(-5.7, 0.14, 11.55), 0.0],
	["crate", Vector3(-3.0, 0.0, -11.2), 0.0], ["crate", Vector3(-2.4, 0.0, -11.3), 0.3],
	["crate", Vector3(0.0, LOFT_Y, 11.0), 0.6],
	# Buckets: one in each stall, on the workbench and shelf, by the doors.
	["bucket", Vector3(-7.4, 0.0, -11.4), 0.0], ["bucket", Vector3(-7.4, 0.0, -7.95), 0.0],
	["bucket", Vector3(-7.4, 0.0, -4.5), 0.0], ["bucket", Vector3(-7.4, 0.0, -1.05), 0.0],
	["bucket", Vector3(-7.45, 0.96, 7.5), 0.0], ["bucket", Vector3(-6.3, 0.79, 11.55), 0.0],
	["bucket", Vector3(2.2, 0.0, 11.5), 0.0], ["bucket", Vector3(-4.0, 0.0, 13.5), 0.0],
	# In the farmhouse: chairs round the dining table, a trash can and a
	# bucket in the kitchen, a log bucket by the fire, a toy crate and a
	# chair in the bedrooms.
	["chair", Vector3(-18.4, 0.3, 2.85), PI], ["chair", Vector3(-17.4, 0.3, 2.85), PI],
	["chair", Vector3(-18.4, 0.3, 4.55), 0.0], ["chair", Vector3(-17.4, 0.3, 4.55), 0.0],
	["trash_can", Vector3(-23.9, 0.3, 2.0), 0.0], ["bucket", Vector3(-24.05, 1.22, 2.8), 0.0],
	["bucket", Vector3(-21.6, 0.3, -2.2), 0.0], ["crate", Vector3(-23.9, 0.3, 6.3), 0.3],
	["chair", Vector3(-16.4, 0.3, 6.4), -0.5],
]

## [kind, point on the wall at the ground, wall's outward normal]: props
## leaning against a wall.
const LEANING := [
	["rake", Vector3(7.85, 0.0, -4.0), Vector3(-1, 0, 0)],
	["rake", Vector3(7.85, 0.0, -3.0), Vector3(-1, 0, 0)],
	["rake", Vector3(-3.4, 0.0, 11.85), Vector3(0, 0, -1)],
	["rake", Vector3(-2.9, 0.0, 11.85), Vector3(0, 0, -1)],
	["rake", Vector3(5.0, 0.0, 12.15), Vector3(0, 0, 1)],
	["rake", Vector3(-4.0, 0.0, -11.85), Vector3(0, 0, 1)],
]

## Hand-placed hiding spots for sandbox hiders and, later, bots (design 12).
const SPOTS := [
	["bale", Vector3(4.3, 0.5, -9.7), 0.0],          # on the hay steps
	["bale", Vector3(-3.8, LOFT_Y, 6.0), 0.0],
	["trash_can", Vector3(4.2, 0.0, 11.2), 0.0],
	["tire", Vector3(6.9, 0.6, 10.9), 0.0],          # on top of the tire stack
	["chair", Vector3(-3.6, 0.0, -10.2), 0.0],
	["crate", Vector3(-3.0, 0.6, -11.2), 0.0],
	["bucket", Vector3(-7.4, 0.0, 1.5), 0.0],        # in the last stall
	["bucket", Vector3(-7.45, 0.96, 6.6), 0.0],      # on the workbench
	["rake", Vector3(7.85, 0.0, -5.0), Vector3(-1, 0, 0)],
	["rake", Vector3(-2.45, 0.0, 11.85), Vector3(0, 0, -1)],
	["chair", Vector3(-16.2, 0.3, -2.1), 0.6],       # a spare chair in the corner by the fire
	["bucket", Vector3(-24.05, 1.22, 3.4), 0.0],     # on the kitchen counter
	["crate", Vector3(-19.0, 0.3, 6.3), 0.2],        # front bedroom
	["trash_can", Vector3(-20.7, 0.3, 6.3), 0.0],    # back bedroom, by the door
]

const LEAN_ANGLE := 0.2  # radians off upright


## Transform of a prop leaning on a wall: the prop's flat side faces the
## wall and its top touches it.
static func lean_transform(kind: String, wall_point: Vector3, normal: Vector3) -> Transform3D:
	var h := Props.size(kind).y
	var b := Basis.looking_at(-normal)                 # local +Z = normal
	b = b * Basis(Vector3.RIGHT, -LEAN_ANGLE)          # tip the top towards the wall
	var base := wall_point + normal * (h * sin(LEAN_ANGLE) + 0.08)
	return Transform3D(b, Vector3(base.x, wall_point.y, base.z))


static func spot_transform(spot: Array) -> Transform3D:
	if spot[2] is Vector3:
		return lean_transform(spot[0], spot[1], spot[2])
	return Transform3D(Basis(Vector3.UP, spot[2]), spot[1])


## Every scenery prop as [kind, transform].
static func scenery() -> Array:
	var out := []
	# Hay corner: bales stacked in steps against the south and east walls,
	# four high at the back down to one at the front.
	for col in [7.3, 6.3, 5.3, 4.3]:
		for row in 4:
			for h in 4 - row:
				out.append(["bale", Transform3D(Basis(), Vector3(col, h * 0.5, -11.5 + row * 0.6))])
	for s in STANDING:
		out.append([s[0], Transform3D(Basis(Vector3.UP, s[2]), s[1])])
	for s in LEANING:
		out.append([s[0], lean_transform(s[0], s[1], s[2])])
	return out


## Where the farmhouse and silo stand (outsides only until the H1 farm).
const HOUSE := Vector3(-20.0, 0.0, 4.0)
const SILO := Vector3(13.5, 0.0, -7.0)


static func build(root: Node3D) -> void:
	var b := Surfaces.Builder.new()
	var solid := StaticBody3D.new()
	solid.name = "Solid"
	solid.add_to_group("nav")
	solid.collision_layer = LAYER_WORLD
	solid.collision_mask = 0
	root.add_child(solid)

	# Ground: grass, with packed dirt at the barn doors and the porch.
	_block(b, "grass", solid, Vector3(70, 1, 70), Vector3(0, -0.5, 0))
	# Grass on out to the horizon (looks only; the play area is 70 m).
	for i in 4:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * PI / 2)
		var side := d.cross(Vector3.UP).abs()
		b.box("grass", side * 470 + d.abs() * 200 + Vector3(0, 0.2, 0), d * 135 + Vector3(0, -0.1, 0))
	for z in [-14.5, 14.5]:
		_block(b, "dirt", null, Vector3(7, 0.02, 5), Vector3(0, 0.01, z))
	_block(b, "dirt", null, Vector3(4.0, 0.02, 5.6), HOUSE + Vector3(9.6, 0.01, FRONT_DOOR))
	var barn_inside := Surfaces.Builder.new()
	_barn(b, solid, barn_inside)
	root.add_child(barn_inside.commit("BarnInside"))
	_house(b, solid, root)
	_silo(b, solid)
	Boundary.build(root, b, solid)
	Meadow.build(root)
	root.add_child(b.commit("Buildings"))
	_tractor(root, solid)

	# Scenery props: one MultiMesh per kind, a solid box each.
	var by_kind := {}
	for s in scenery():
		by_kind.get_or_add(s[0], []).append(s[1])
	var props := Node3D.new()
	props.name = "Scenery"
	props.add_to_group("nav")
	root.add_child(props)
	for kind in by_kind:
		var xforms: Array = by_kind[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Props.mesh(kind)
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = kind
		props.add_child(mmi)
		for xf in xforms:
			props.add_child(prop_body(kind, xf))


## The red barn: board-and-batten siding, white trim, open sliding doors
## with X braces, a metal roof, plank floors.
static func _barn(b: Surfaces.Builder, solid: StaticBody3D, inside: Surfaces.Builder) -> void:
	_block(inside, "floor", null, Vector3(15.7, 0.02, 23.7), Vector3(0, 0.01, 0))
	for x in [-8.0, 8.0]:
		_block(b, "barn_siding", solid, Vector3(0.3, 5, 24.3), Vector3(x, 2.5, 0))
	for z in [-12.0, 12.0]:
		# The walls either side of the doorway end inside its posts, and the
		# wall above it inside its beam: no wall face near the white trim,
		# where they flickered against each other on phones.
		for x in [-5.05, 5.05]:
			_block(b, "barn_siding", solid, Vector3(5.9, 5, 0.3), Vector3(x, 2.5, z))
		_block(b, "barn_siding", solid, Vector3(4.2, 0.9, 0.3), Vector3(0, 4.55, z))
		var out: float = signf(z)
		# Gable: outside and inside faces.
		var zo: float = z + out * 0.15
		var zi: float = z - out * 0.15
		if out > 0:
			b.tri("barn_siding", Vector3(-8, 5, zo), Vector3(8, 5, zo), Vector3(0, 8, zo))
			b.tri("barn_siding", Vector3(-8, 5, zi), Vector3(0, 8, zi), Vector3(8, 5, zi))
		else:
			b.tri("barn_siding", Vector3(-8, 5, zo), Vector3(0, 8, zo), Vector3(8, 5, zo))
			b.tri("barn_siding", Vector3(-8, 5, zi), Vector3(8, 5, zi), Vector3(0, 8, zi))
		# Trim: door frame, hayloft door, corners.
		var tz: float = z + out * 0.11      # their back ends sit inside the wall, not flush with its inner face
		# Door posts and beam (the walls' cut ends are hidden inside them).
		for x in [-2.1, 2.1]:
			_block(b, "trim", null, Vector3(0.26, 4.27, 0.42), Vector3(x, 2.135, tz))
		_block(b, "trim", null, Vector3(4.5, 0.26, 0.42), Vector3(0, 4.1, tz))
		_frame(b, Vector3(0, 6.1, z + out * 0.17), Vector2(2.0, 1.8), out)
		_block(b, "dark", null, Vector3(1.8, 1.6, 0.04), Vector3(0, 6.1, z + out * 0.155))
		for x in [-8.0, 8.0]:
			_block(b, "trim", null, Vector3(0.42, 5.04, 0.42), Vector3(x, 2.52, z))    # into the roof, not level with the wall tops
		# Sliding doors, slid open, and their track.
		_block(b, "dark", null, Vector3(10.2, 0.14, 0.12), Vector3(0, 4.3, z + out * 0.24))
		for side in [-1.0, 1.0]:
			_barn_door(b, solid, Vector3(side * 3.15, 2.05, z + out * 0.25), out)
	# Roof: two slopes from the eaves (5 m) to the ridge (8 m), overhanging.
	var slope := atan2(3.0, 8.0)
	for side in [-1.0, 1.0]:
		var rb := Basis(Vector3.BACK, side * -slope)
		_block(b, "barn_roof", solid, Vector3(9.4, 0.12, 25.4), Vector3(side * 4.2, 6.55, 0), rb)
	# The inside is its own mesh ("BarnInside"), left undrawn when nobody
	# can see it (main.gd).
	_stalls(inside, solid)
	_tool_corner(inside, solid)
	# Hayloft over the north third, its railing, and a ramp up the east wall.
	_block(inside, "floor", solid, Vector3(15.7, 0.3, 7.85), Vector3(0, LOFT_Y - 0.15, 7.92))
	_block(inside, "floor", solid, Vector3(13.4, 0.9, 0.12), Vector3(-1.15, LOFT_Y + 0.45, 4.05))
	var run := Vector3(0, LOFT_Y, 6.2)
	var ramp_basis := Basis(Vector3.RIGHT, -atan2(run.y, run.z))
	_block(inside, "floor", solid, Vector3(1.4, 0.2, run.length()), Vector3(7.1, LOFT_Y / 2 - 0.1, 4.0 - run.z / 2), ramp_basis)


## Four horse stalls down the west wall: board walls with black bars above,
## a front with an open gate, straw bedding, a hay rack and a water bucket.
static func _stalls(b: Surfaces.Builder, solid: StaticBody3D) -> void:
	var back := -7.85
	var depth := STALL_FRONT - back
	var mid_x := (back + STALL_FRONT) / 2
	for z in STALL_EDGES.slice(1):
		_bar_wall(b, solid, Vector3(mid_x, 0, z), depth, "x")
	for i in STALL_EDGES.size() - 1:
		var z0: float = STALL_EDGES[i]
		var z1: float = STALL_EDGES[i + 1]
		# Front: boards and bars along 2 m, then the gate, swung open.
		var front_len := (z1 - z0) - 1.35
		_bar_wall(b, solid, Vector3(STALL_FRONT, 0, z0 + front_len / 2), front_len, "z")
		_block(b, "floor", solid, Vector3(0.14, 2.35, 0.14), Vector3(STALL_FRONT, 1.17, z1 - 0.05))
		var gate_at := Vector3(STALL_FRONT + 0.62, 0, z1 - 1.35)
		_block(b, "floor", solid, Vector3(1.2, 1.15, 0.06), gate_at + Vector3(0, 0.7, 0))
		for y in [0.25, 1.15]:
			_block(b, "bars", null, Vector3(1.24, 0.06, 0.08), gate_at + Vector3(0, y, 0))
		# Straw bedding with a heap or two.
		_block(b, "straw", null, Vector3(depth - 0.1, 0.03, z1 - z0 - 0.12), Vector3(mid_x, 0.035, (z0 + z1) / 2))
		b.dome("straw", 0.75, 0.22, Vector3(mid_x - 0.6, 0.03, (z0 + z1) / 2 + 0.5), 16, 4)
		# Hay rack on the back wall, with hay in it.
		var rz := (z0 + z1) / 2
		_block(b, "bars", null, Vector3(0.05, 0.05, 1.3), Vector3(back + 0.45, 1.85, rz))
		_block(b, "bars", null, Vector3(0.05, 0.05, 1.3), Vector3(back + 0.04, 1.15, rz))
		var slope := atan2(0.41, 0.7)
		for k in 7:
			var bz := rz - 0.6 + k * 0.2
			_block(b, "bars", null, Vector3(0.03, 0.81, 0.03), Vector3(back + 0.245, 1.5, bz), Basis(Vector3.BACK, slope))
		_block(b, "straw", null, Vector3(0.3, 0.5, 1.2), Vector3(back + 0.2, 1.62, rz), Basis(Vector3.BACK, slope * 0.6))


## A stall wall: boards to 1.3 m, black bars above to 2.2 m. `along` is the
## axis it runs along ("x" or "z"); `at` its middle at the floor.
static func _bar_wall(b: Surfaces.Builder, solid: StaticBody3D, at: Vector3, length: float, along: String) -> void:
	var d := Vector3(1, 0, 0) if along == "x" else Vector3(0, 0, 1)
	var thin := Vector3(0, 0, 1) if along == "x" else Vector3(1, 0, 0)
	var size := func(l: float, h: float, t: float) -> Vector3: return d * l + Vector3(0, h, 0) + thin * t
	_block(b, "floor", null, size.call(length, 1.3, 0.08), at + Vector3(0, 0.65, 0))
	_block(b, "bars", null, size.call(length, 0.06, 0.1), at + Vector3(0, 2.2, 0))
	var n := int(length / 0.16)
	for k in n:
		var off := -length / 2 + (k + 0.5) * length / n
		_block(b, "bars", null, size.call(0.03, 0.9, 0.03), at + d * off + Vector3(0, 1.75, 0))
	# One solid box for the whole wall: you can't jump over 2.2 m.
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size.call(length, 2.25, 0.12)
	cs.shape = box
	cs.position = at + Vector3(0, 1.125, 0)
	solid.add_child(cs)


## The tool corner under the loft (north-west): a workbench with a pegboard
## of hanging tools, shelves, and long-handled tools on the north wall.
static func _tool_corner(b: Surfaces.Builder, solid: StaticBody3D) -> void:
	var wall := -7.85
	var bench := Vector3(wall + 0.38, 0, 7.2)
	_block(b, "floor", solid, Vector3(0.75, 0.08, 4.0), bench + Vector3(0, 0.92, 0))
	_block(b, "floor", null, Vector3(0.7, 0.04, 3.9), bench + Vector3(0, 0.25, 0))
	for z in [-1.9, 1.9]:
		for x in [-0.3, 0.3]:
			_block(b, "handle", null, Vector3(0.07, 0.88, 0.07), bench + Vector3(x, 0.44, z))
	# On the bench: a toolbox, a vise, paint cans.
	_block(b, "toolbox", solid, Vector3(0.32, 0.24, 0.55), bench + Vector3(0, 1.08, -1.2))
	_block(b, "metal", null, Vector3(0.26, 0.03, 0.3), bench + Vector3(0, 1.21, -1.2))
	_block(b, "metal", null, Vector3(0.2, 0.18, 0.12), bench + Vector3(0.2, 1.05, 0.9))
	for i in 3:
		b.cylinder("metal", 0.08, 0.16, bench + Vector3(-0.1 + i * 0.03, 0.96, 1.5 + i * 0.18), 12)
	# Pegboard and hanging tools: hammers, wrenches, a saw, screwdrivers.
	var pb := Vector3(wall + 0.02, 1.75, 7.2)
	_block(b, "pegboard", null, Vector3(0.03, 1.1, 3.6), pb)
	var tool_x := wall + 0.06
	for i in 3:
		var tz := 5.7 + i * 0.35
		_block(b, "handle", null, Vector3(0.03, 0.34, 0.035), Vector3(tool_x, 1.6, tz))
		_block(b, "metal", null, Vector3(0.04, 0.05, 0.14), Vector3(tool_x, 1.79, tz))
	for i in 4:
		var wz := 6.9 + i * 0.16
		var l := 0.18 + i * 0.05
		_block(b, "metal", null, Vector3(0.02, l, 0.035), Vector3(tool_x, 1.95 - l / 2, wz))
	_block(b, "metal", null, Vector3(0.015, 0.16, 0.6), Vector3(tool_x, 1.55, 7.9))
	_block(b, "handle", null, Vector3(0.04, 0.14, 0.12), Vector3(tool_x, 1.58, 8.25))
	for i in 4:
		var sz := 8.6 + i * 0.12
		_block(b, "toolbox", null, Vector3(0.03, 0.1, 0.03), Vector3(tool_x, 1.95, sz))
		_block(b, "metal", null, Vector3(0.015, 0.16, 0.015), Vector3(tool_x, 1.82, sz))
	# Shelves on the north wall.
	var sh := Vector3(-6.3, 0, 11.6)
	for x in [-1.28, 1.28]:
		for z in [-0.22, 0.22]:
			_block(b, "metal", solid, Vector3(0.05, 2.2, 0.05), sh + Vector3(x, 1.1, z))
	for y in [0.12, 0.77, 1.42, 2.07]:
		_block(b, "floor", solid, Vector3(2.6, 0.04, 0.5), sh + Vector3(0, y, 0))
	for i in 6:
		b.cylinder("toolbox" if i % 2 == 0 else "metal", 0.09, 0.18, sh + Vector3(-1.1 + i * 0.35, 1.44, 0.0), 12)
	_block(b, "toolbox", null, Vector3(0.5, 0.3, 0.35), sh + Vector3(0.6, 2.24, 0))
	# Long tools hanging on the north wall: a shovel, a pitchfork, a hoe.
	for i in 3:
		var tx := -4.8 + i * 0.4
		var wz := 11.8
		_block(b, "handle", null, Vector3(0.035, 1.3, 0.035), Vector3(tx, 1.25, wz))
		match i:
			0:
				_block(b, "metal", null, Vector3(0.24, 0.32, 0.02), Vector3(tx, 0.48, wz))
			1:
				for t in 4:
					_block(b, "metal", null, Vector3(0.015, 0.3, 0.015), Vector3(tx - 0.09 + t * 0.06, 0.45, wz))
				_block(b, "metal", null, Vector3(0.22, 0.03, 0.02), Vector3(tx, 0.6, wz))
			2:
				_block(b, "metal", null, Vector3(0.18, 0.12, 0.015), Vector3(tx, 0.56, wz - 0.03))
	_block(b, "handle", null, Vector3(1.3, 0.05, 0.04), Vector3(-4.4, 1.92, 11.83))


## The tractor bay: the tractor model, parked facing the north door, with a
## few solid boxes for its body and wheels.
static func _tractor(root: Node3D, solid: StaticBody3D) -> void:
	var path := "res://assets/models/tractor.glb"
	if not ResourceLoader.exists(path):
		return
	var inst := (load(path) as PackedScene).instantiate()
	var mi := inst.find_children("*", "MeshInstance3D", true, false)
	if mi.is_empty():
		inst.free()
		return
	var t := MeshInstance3D.new()
	t.name = "Tractor"
	t.mesh = (mi[0] as MeshInstance3D).mesh
	# Keep the model's own offset (the tractor's origin isn't at its base):
	# without it the tractor sat 0.5 m into the floor, off its solid boxes.
	var own := (mi[0] as Node3D).transform
	inst.free()
	t.transform = Transform3D(Basis(Vector3.UP, PI), TRACTOR) * own
	root.add_child(t)
	for box in [[Vector3(1.95, 1.5, 1.6), Vector3(0, 0.75, -0.75)], [Vector3(1.35, 1.4, 2.2), Vector3(0, 0.7, 0.6)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = box[0]
		cs.shape = bs
		cs.position = TRACTOR + box[1]
		solid.add_child(cs)


## One leaf of a sliding barn door: red boards in a white frame with an X.
static func _barn_door(b: Surfaces.Builder, solid: StaticBody3D, at: Vector3, out: float) -> void:
	var w := 2.1
	var h := 4.1
	_block(b, "barn_siding", solid, Vector3(w, h, 0.1), at)
	var f := at + Vector3(0, 0, out * 0.07)
	_frame(b, f, Vector2(w, h), out)
	var diag := Vector2(w - 0.3, h - 0.3)
	var ang := atan2(diag.y, diag.x)
	for sgn in [-1.0, 1.0]:
		_block(b, "trim", null, Vector3(diag.length(), 0.16, 0.05), f, Basis(Vector3.BACK, sgn * ang))


## A white trim frame (width x height) facing out along z.
static func _frame(b: Surfaces.Builder, at: Vector3, size: Vector2, out: float) -> void:
	var t := 0.16
	for x in [-1.0, 1.0]:
		_block(b, "trim", null, Vector3(t, size.y, 0.05), at + Vector3(x * (size.x - t) / 2, 0, 0))
	for y in [-1.0, 1.0]:
		_block(b, "trim", null, Vector3(size.x, t, 0.05), at + Vector3(0, y * (size.y - t) / 2, 0))


## The farmhouse (owner, 2026-11-28): a one-floor rambler, white lap siding
## on a concrete footing under a low shingle roof. Inside is mostly one open
## room: a fieldstone fireplace with a rocking chair and a sofa at one end,
## the kitchen (counters, island) and a dining table in the middle, and two
## bedrooms off it through wide doorways, joined by a door between them.
## A front door to the porch and a back door to the yard. Simple to search.
## The inside (linings, furniture, fireplace front) is its own mesh,
## "HouseInside", so it can be left undrawn when nobody can see it.
const HOUSE_FLOOR := 0.3          # level with the porch
const HOUSE_HALF := Vector2(4.5, 7.0)   # half size: x (front to back), z
const HOUSE_TOP := 3.6            # ceiling (owner, 2026-11-28: higher)
const FRONT_DOOR := -2.5          # z, local
const BACK_DOOR := -3.0
const WING := 1.6                 # z where the bedrooms begin
const DOOR_W := 1.2
const DOOR_H := 2.2
const ROCKER := Vector3(1.15, HOUSE_FLOOR, -4.9)   # local, facing the fire


static func _house(b: Surfaces.Builder, solid: StaticBody3D, root: Node3D = null) -> void:
	var c := HOUSE
	var f := HOUSE_FLOOR
	var hw := HOUSE_HALF.x
	var hl := HOUSE_HALF.y
	var top := HOUSE_TOP
	var rise := 1.5
	var t := 0.25
	var ix := hw - t / 2
	var iz := hl - t / 2
	var inside := Surfaces.Builder.new()
	_block(b, "concrete", solid, Vector3(hw * 2 + 0.3, f, hl * 2 + 0.3), c + Vector3(0, f / 2, 0))
	_block(inside, "floor", null, Vector3(hw * 2 - t, 0.02, hl * 2 - t), c + Vector3(0, f + 0.01, 0))
	# Windows: [along, centre height].
	var front_wins := [[c.z - 5.2, 1.9], [c.z + 0.6, 1.9], [c.z + 4.4, 1.9]]
	var back_wins := [[c.z - 5.2, 1.9], [c.z + 0.3, 1.9], [c.z + 4.4, 1.9]]
	var south_wins := [[c.x - 2.3, 1.9], [c.x + 2.3, 1.9]]
	var north_wins := [[c.x - 2.2, 1.9], [c.x + 2.2, 1.9]]
	_wall_along_z(b, solid, "house_siding", c.x + hw, c.z - hl, c.z + hl, f, top, t, [c.z + FRONT_DOOR], front_wins)
	_wall_along_z(b, solid, "house_siding", c.x - hw, c.z - hl, c.z + hl, f, top, t, [c.z + BACK_DOOR], back_wins)
	_wall_along_x(b, solid, "house_siding", c.z - hl, c.x - hw, c.x + hw, f, top, t, [], south_wins)
	_wall_along_x(b, solid, "house_siding", c.z + hl, c.x - hw, c.x + hw, f, top, t, [], north_wins)
	for w in front_wins:
		_window(b, Vector3(c.x + hw + WIN_OUT, w[1], w[0]), "x", 1.0)
		_pane(inside, Vector3(c.x + ix - 0.01, w[1], w[0]), "x")
	for w in back_wins:
		_window(b, Vector3(c.x - hw - WIN_OUT, w[1], w[0]), "x", -1.0)
		_pane(inside, Vector3(c.x - ix + 0.01, w[1], w[0]), "x")
	for w in south_wins:
		_window(b, Vector3(w[0], w[1], c.z - hl - WIN_OUT), "z", -1.0)
		_pane(inside, Vector3(w[0], w[1], c.z - iz + 0.01), "z")
	for w in north_wins:
		_window(b, Vector3(w[0], w[1], c.z + hl + WIN_OUT), "z", 1.0)
		_pane(inside, Vector3(w[0], w[1], c.z + iz - 0.01), "z")
	# Gables under the low roof.
	for z in [-hl, hl]:
		var zo: float = c.z + z + signf(z) * 0.125
		var l := Vector3(c.x - hw, top, zo)
		var r := Vector3(c.x + hw, top, zo)
		var apex := Vector3(c.x, top + rise, zo)
		if z > 0:
			b.tri("house_siding", l, r, apex)
		else:
			b.tri("house_siding", l, apex, r)
	for x in [-hw, hw]:
		for z in [-hl, hl]:
			_block(b, "trim", null, Vector3(0.36, top - f + 0.04, 0.36), c + Vector3(x, (top + f + 0.04) / 2, z))
	# Wallpaper lining the outer walls, and the ceiling.
	# (Up into the ceiling slab, not level with its top: they'd flicker.)
	var lt := top - 0.03
	_wall_along_z(inside, null, "wallpaper", c.x + ix - 0.01, c.z - iz, c.z + iz, f, lt, 0.02, [c.z + FRONT_DOOR], front_wins)
	_wall_along_z(inside, null, "wallpaper", c.x - ix + 0.01, c.z - iz, c.z + iz, f, lt, 0.02, [c.z + BACK_DOOR], back_wins)
	_wall_along_x(inside, null, "wallpaper", c.z - iz + 0.01, c.x - ix, c.x + ix, f, lt, 0.02, [], south_wins)
	_wall_along_x(inside, null, "wallpaper", c.z + iz - 0.01, c.x - ix, c.x + ix, f, lt, 0.02, [], north_wins)
	_block(inside, "plaster", null, Vector3(ix * 2, 0.1, iz * 2), c + Vector3(0, top - 0.05, 0))
	# Doors swung open inwards, and their frames.
	_block(inside, "door", null, Vector3(1.05, 2.15, 0.06), c + Vector3(hw - 0.66, f + 1.08, FRONT_DOOR - 0.645))
	_frame_x(b, c + Vector3(hw + 0.15, f + DOOR_H / 2 + 0.05, FRONT_DOOR), Vector2(DOOR_W + 0.25, DOOR_H + 0.15))
	_block(inside, "door", null, Vector3(1.05, 2.15, 0.06), c + Vector3(-hw + 0.66, f + 1.08, BACK_DOOR + 0.645))
	_frame_x(b, c + Vector3(-hw - 0.15, f + DOOR_H / 2 + 0.05, BACK_DOOR), Vector2(DOOR_W + 0.25, DOOR_H + 0.15))
	# The bedroom wing: a wall across with two wide doorways, and a wall
	# between the bedrooms with a door, so you can go round.
	_wall_along_x(inside, solid, "wallpaper", c.z + WING, c.x - ix, c.x + ix, f, top - 0.05, 0.12, [c.x - 2.2, c.x + 2.2])
	_wall_along_z(inside, solid, "wallpaper", c.x, c.z + WING, c.z + iz, f, top - 0.05, 0.12, [c.z + 4.6])
	_fireplace(b, inside, solid, c, iz, hl, top + rise)
	_furnish(inside, solid, c)
	if root:
		var mi := inside.commit("HouseInside")
		root.add_child(mi)
		_model(root, solid, "rocking_chair", Transform3D(Basis(Vector3.UP, 0.6), c + ROCKER), [[Vector3(0.62, 1.1, 0.95), Vector3(0, 0.55, 0)]])
	# Roof: low pitch, overhanging 0.6 m all round.
	var ang := atan2(rise, hw)
	var rrun := hw + 0.6
	var slab := rrun / cos(ang)
	for side in [-1.0, 1.0]:
		var rbs := Basis(Vector3.BACK, side * -ang)
		var mid := Vector3(c.x + side * rrun / 2, top + rise - tan(ang) * rrun / 2 + 0.06, c.z)
		_block(b, "shingles", solid, Vector3(slab, 0.14, hl * 2 + 1.2), mid, rbs)
	# Porch at the front door: level with the floor, a ramp up its step,
	# a roof on two posts.
	var pz := c.z + FRONT_DOOR
	_block(b, "concrete", solid, Vector3(2.6, f, 5.6), Vector3(c.x + hw + 1.3, f / 2, pz))
	_block(b, "concrete", null, Vector3(0.5, 0.15, 2.0), Vector3(c.x + hw + 2.85, 0.075, pz))
	# Walk-up ramps (no jumping, owner 2026-11-28): low end on the ground,
	# high end level with the porch, and the same at the back door.
	_ramp(solid, Vector3(c.x + hw + 2.6, f, pz), 1.0, 2.0)
	_ramp(solid, Vector3(c.x - hw - 0.15, f, c.z + BACK_DOOR), -1.0, 1.6)
	_block(b, "concrete", null, Vector3(0.5, 0.15, 1.6), Vector3(c.x - hw - 0.4, 0.075, c.z + BACK_DOOR))
	for z in [-2.6, 2.6]:
		_block(b, "trim", solid, Vector3(0.18, 2.85, 0.18), Vector3(c.x + hw + 2.45, f + 1.425, pz + z))
	_block(b, "shingles", solid, Vector3(3.0, 0.12, 6.0), Vector3(c.x + hw + 1.35, 3.3, pz), Basis(Vector3.BACK, -0.15))
	# Warm light from the fire, and a lamp in the kitchen and each bedroom.
	if root and Props.house_lamps:
		for l in [[Vector3(0, f + 0.7, -iz + 1.1), Color(1.0, 0.62, 0.3), 1.3, 5.5], [Vector3(-1.0, 3.0, -0.3), Color(1.0, 0.88, 0.7), 0.9, 5.5], [Vector3(-2.2, 3.0, 4.2), Color(1.0, 0.88, 0.7), 0.8, 4.5], [Vector3(2.2, 3.0, 4.2), Color(1.0, 0.88, 0.7), 0.8, 4.5]]:
			lamp(root, c + l[0], l[3], l[2], l[1], f)


## A ramp from the ground up to `top` (its high edge at `edge`), running
## out along x in direction `out` (+1 or -1), `wide` across, 1.3 m long.
static func _ramp(solid: StaticBody3D, edge: Vector3, out: float, wide: float) -> void:
	var run := 1.3
	var ang := atan2(edge.y, run)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(sqrt(run * run + edge.y * edge.y), 0.1, wide)
	cs.shape = bs
	# Tilted so the far end (out) is low: about z, negative for +x.
	var basis := Basis(Vector3.BACK, -out * ang)
	cs.transform = Transform3D(basis, Vector3(edge.x + out * run / 2, edge.y / 2 - 0.05 * cos(ang), edge.z))
	solid.add_child(cs)


## The fireplace on the south end wall: a fieldstone surround with a dark
## firebox, logs and glowing embers, a wooden mantel, the stone chimney
## breast up to the ceiling, a stone hearth, and the chimney outside rising
## above the roof.
static func _fireplace(b: Surfaces.Builder, inside: Surfaces.Builder, solid: StaticBody3D, c: Vector3, iz: float, hl: float, ridge: float) -> void:
	var f := HOUSE_FLOOR
	var face := c.z - iz + 0.6
	_block(inside, "fieldstone", solid, Vector3(2.3, 1.35, 0.6), Vector3(c.x, f + 0.675, c.z - iz + 0.3))
	_block(inside, "dark", null, Vector3(0.95, 0.72, 0.03), Vector3(c.x, f + 0.44, face + 0.005))
	for i in 2:
		_block(inside, "handle", null, Vector3(0.75, 0.11, 0.11), Vector3(c.x, f + 0.16 + i * 0.1, face + 0.06), Basis(Vector3.UP, 0.12 - i * 0.24))
	_block(inside, "ember", null, Vector3(0.6, 0.14, 0.04), Vector3(c.x, f + 0.3, face + 0.03))
	_block(inside, "handle", solid, Vector3(2.5, 0.1, 0.36), Vector3(c.x, f + 1.4, c.z - iz + 0.42))
	_block(inside, "fieldstone", null, Vector3(1.5, HOUSE_TOP - f - 1.48, 0.45), Vector3(c.x, (HOUSE_TOP - 0.03 + f + 1.45) / 2, c.z - iz + 0.225))
	_block(inside, "fieldstone", null, Vector3(2.6, 0.05, 0.7), Vector3(c.x, f + 0.025, face + 0.35))
	var h := ridge + 0.9
	_block(b, "fieldstone", solid, Vector3(1.5, h, 0.9), Vector3(c.x, h / 2, c.z - hl - 0.45))


## Each building's inside is drawn only when someone could see it: not while
## you're inside the other building, and only within a sensible distance
## outside (owner's idea, 2026-11-28). `insides`: {"barn": [nodes],
## "house": [nodes]}, from inside_nodes().
const BARN_RECT := Rect2(-8.15, -12.15, 16.3, 24.3)
const BARN_SEEN := 22.0           # m from its walls: you can see in the doors
const HOUSE_SEEN := 18.0          # through the windows and doors


static func inside_nodes(root: Node) -> Dictionary:
	var out := {"barn": [], "house": []}
	for n in ["BarnInside", "Tractor"]:
		var node := root.find_child(n, true, false)
		if node:
			out["barn"].append(node)
	for n in ["HouseInside", "RockingChair"]:
		var node := root.find_child(n, true, false)
		if node:
			out["house"].append(node)
	return out


static func house_rect() -> Rect2:
	return Rect2(HOUSE.x - HOUSE_HALF.x, HOUSE.z - HOUSE_HALF.y, HOUSE_HALF.x * 2, HOUSE_HALF.y * 2)


## Which insides to draw from `eye` (world position of the camera).
static func insides_seen(eye: Vector3) -> Dictionary:
	var p := Vector2(eye.x, eye.z)
	var in_barn := BARN_RECT.has_point(p) and eye.y < 8.0
	var in_house := house_rect().has_point(p) and eye.y < HOUSE_TOP + 1.0
	return {
		"barn": in_barn or (not in_house and _rect_distance(BARN_RECT, p) < BARN_SEEN),
		"house": in_house or (not in_barn and _rect_distance(house_rect(), p) < HOUSE_SEEN),
	}


static func cull_insides(insides: Dictionary, eye: Vector3) -> void:
	var seen := insides_seen(eye)
	for k in insides:
		for n: Node3D in insides[k]:
			if is_instance_valid(n) and n.visible != seen[k]:
				n.visible = seen[k]


static func _rect_distance(r: Rect2, p: Vector2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return sqrt(dx * dx + dz * dz)


## A Blender model placed as scenery, with solid boxes ([size, centre] in
## the model's own space).
static func _model(root: Node3D, solid: StaticBody3D, name: String, xf: Transform3D, boxes: Array) -> void:
	var path := "res://assets/models/%s.glb" % name
	if not ResourceLoader.exists(path):
		return
	var inst := (load(path) as PackedScene).instantiate()
	var mi := inst.find_children("*", "MeshInstance3D", true, false)
	if mi.is_empty():
		inst.free()
		return
	var m := MeshInstance3D.new()
	m.name = name.to_pascal_case()
	m.mesh = (mi[0] as MeshInstance3D).mesh
	var own := (mi[0] as Node3D).transform
	inst.free()
	m.transform = xf * own
	root.add_child(m)
	for box in boxes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = box[0]
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis(), box[1])
		solid.add_child(cs)


const WIN_W := 1.0
const WIN_OUT := 0.17       # window frames' distance out from the wall's middle: clear of the opening's edges
const WIN_H := 1.35


## A wall running along z at `x`, from z0 to z1, y0 to y1, with 1.2 m
## doorways centred at `doors` (z) and window openings at `windows`
## ([z, centre height]). Windows are open to the eye but not to bodies:
## the collision has only the doorways cut out.
static func _wall_along_z(b: Surfaces.Builder, solid: StaticBody3D, surf: String, x: float, z0: float, z1: float, y0: float, y1: float, thick: float, doors: Array, windows := []) -> void:
	_wall(b, solid, surf, "z", x, z0, z1, y0, y1, thick, doors, windows)


static func _wall_along_x(b: Surfaces.Builder, solid: StaticBody3D, surf: String, z: float, x0: float, x1: float, y0: float, y1: float, thick: float, doors: Array, windows := []) -> void:
	_wall(b, solid, surf, "x", z, x0, x1, y0, y1, thick, doors, windows)


static func _wall(b: Surfaces.Builder, solid: StaticBody3D, surf: String, axis: String, fixed: float, a0: float, a1: float, y0: float, y1: float, thick: float, doors: Array, windows: Array) -> void:
	var door_holes := []
	for d in doors:
		door_holes.append([d - DOOR_W / 2, d + DOOR_W / 2, y0, y0 + DOOR_H])
	var holes := door_holes.duplicate()
	for w in windows:
		if w[1] - WIN_H / 2 > y0 and w[1] + WIN_H / 2 < y1:
			holes.append([w[0] - WIN_W / 2, w[0] + WIN_W / 2, w[1] - WIN_H / 2, w[1] + WIN_H / 2])
	_wall_pieces(b, null, surf, axis, fixed, a0, a1, y0, y1, thick, holes)
	if solid:
		_wall_pieces(null, solid, surf, axis, fixed, a0, a1, y0, y1, thick, door_holes)


## Fills a wall rectangle with boxes around rectangular holes ([a0, a1,
## y0, y1] each): column by column between hole edges.
static func _wall_pieces(b: Surfaces.Builder, solid: StaticBody3D, surf: String, axis: String, fixed: float, a0: float, a1: float, y0: float, y1: float, thick: float, holes: Array) -> void:
	var edges := [a0, a1]
	for h in holes:
		for e in [h[0], h[1]]:
			if e > a0 and e < a1 and not edges.has(e):
				edges.append(e)
	edges.sort()
	for i in edges.size() - 1:
		var p: float = edges[i]
		var q: float = edges[i + 1]
		if q - p < 0.001:
			continue
		var mid := (p + q) / 2
		var gaps := holes.filter(func(h): return h[0] <= mid and mid <= h[1])
		gaps.sort_custom(func(g, k): return g[2] < k[2])
		var spans := []
		var cur := y0
		for g in gaps:
			if g[2] > cur:
				spans.append([cur, g[2]])
			cur = maxf(cur, g[3])
		if y1 > cur:
			spans.append([cur, y1])
		for sp in spans:
			var size := Vector3(thick, sp[1] - sp[0], q - p) if axis == "z" else Vector3(q - p, sp[1] - sp[0], thick)
			var at := Vector3(fixed, (sp[0] + sp[1]) / 2, mid) if axis == "z" else Vector3(mid, (sp[0] + sp[1]) / 2, fixed)
			if b:
				b.box(surf, size, at)
			if solid:
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = size
				cs.shape = box
				cs.position = at
				solid.add_child(cs)


## A window seen from inside: its white frame (the glass is outside).
static func _pane(b: Surfaces.Builder, at: Vector3, axis: String) -> void:
	var s := func(along: float, up: float, thick: float) -> Vector3:
		return Vector3(thick, up, along) if axis == "x" else Vector3(along, up, thick)
	_block(b, "trim", null, s.call(1.24, 0.1, 0.05), at + Vector3(0, 0.72, 0))
	_block(b, "trim", null, s.call(1.3, 0.1, 0.12), at + Vector3(0, -0.72, 0))


## Furniture: a few big pieces in each part of the house for hiders to sit
## beside and seekers to search. Local coordinates from the house's centre.
static func _furnish(b: Surfaces.Builder, solid: StaticBody3D, c: Vector3) -> void:
	var f := HOUSE_FLOOR
	var ix := HOUSE_HALF.x - 0.125
	var iz := HOUSE_HALF.y - 0.125
	var piece := func(surf: String, size: Vector3, at: Vector3, collide := true) -> void:
		_block(b, surf, solid if collide else null, size, c + at + Vector3(0, size.y / 2, 0))
	# By the fire: a rug, the sofa facing the fire, a coffee table, a side
	# table by the rocking chair, and a bookshelf in the corner.
	piece.call("rug", Vector3(2.8, 0.01, 2.0), Vector3(0.2, f + 0.02, -4.5), false)
	piece.call("fabric", Vector3(2.2, 0.45, 0.9), Vector3(-0.4, f, -2.85))
	piece.call("fabric", Vector3(2.2, 0.55, 0.22), Vector3(-0.4, f + 0.45, -2.4))
	for x in [-1.45, 0.65]:
		piece.call("fabric", Vector3(0.2, 0.25, 0.9), Vector3(x, f + 0.45, -2.85), false)
	piece.call("handle", Vector3(1.0, 0.4, 0.6), Vector3(-0.4, f, -3.95))
	piece.call("handle", Vector3(0.4, 0.55, 0.4), Vector3(2.05, f, -5.7))
	piece.call("handle", Vector3(1.2, 1.8, 0.35), Vector3(-3.6, f, -iz + 0.2))
	for i in 3:
		for k in 4:
			var col: String = ["blanket", "fabric", "fabric2", "linen", "rug"][(i + k) % 5]
			piece.call(col, Vector3(0.22, 0.3, 0.18), Vector3(-4.0 + k * 0.26, f + 0.15 + i * 0.55, -iz + 0.42), false)
	# Kitchen along the back wall: counters with a stove and sink, the
	# fridge, and an island.
	piece.call("cabinet", Vector3(0.65, 0.88, 2.5), Vector3(-ix + 0.33, f, -0.45))
	piece.call("counter", Vector3(0.7, 0.04, 2.5), Vector3(-ix + 0.33, f + 0.88, -0.45), false)
	piece.call("counter", Vector3(0.55, 0.02, 0.6), Vector3(-ix + 0.33, f + 0.92, -1.2), false)
	piece.call("metal", Vector3(0.45, 0.02, 0.5), Vector3(-ix + 0.33, f + 0.92, 0.3), false)
	piece.call("appliance", Vector3(0.75, 1.85, 0.7), Vector3(-ix + 0.38, f, 1.17))
	piece.call("cabinet", Vector3(0.9, 0.88, 1.8), Vector3(-2.2, f, -0.4))
	piece.call("counter", Vector3(1.0, 0.04, 1.9), Vector3(-2.2, f + 0.88, -0.4), false)
	# Dining table by the front windows (chairs are hider props).
	piece.call("handle", Vector3(1.6, 0.06, 0.9), Vector3(2.1, f + 0.72, -0.3))
	for x in [1.4, 2.8]:
		for z in [-0.65, 0.05]:
			piece.call("handle", Vector3(0.06, 0.72, 0.06), Vector3(x, f, z), false)
	var tc := CollisionShape3D.new()
	var tb := BoxShape3D.new()
	tb.size = Vector3(1.6, 0.78, 0.9)
	tc.shape = tb
	tc.position = c + Vector3(2.1, f + 0.39, -0.3)
	solid.add_child(tc)
	# Bedroom A (back): a bed along the outer wall, nightstand, wardrobe.
	_bed(piece, Vector3(-3.3, f, 5.6), true)
	piece.call("handle", Vector3(0.45, 0.55, 0.45), Vector3(-4.05, f, 6.5))
	piece.call("handle", Vector3(1.0, 2.0, 0.55), Vector3(-1.0, f, iz - 0.3))
	# Bedroom B (front): a bed against the middle wall, a dresser, a rug.
	_bed(piece, Vector3(1.1, f, 6.0), true)
	piece.call("handle", Vector3(1.2, 0.9, 0.5), Vector3(3.4, f, iz - 0.3))
	piece.call("rug", Vector3(1.8, 0.01, 1.2), Vector3(2.4, f + 0.02, 3.4), false)


## A bed: frame, mattress, blanket and pillow. `along_x`: lying along x.
static func _bed(piece: Callable, at: Vector3, along_x: bool) -> void:
	var sz := Vector3(2.0, 0.3, 1.2) if along_x else Vector3(1.4, 0.3, 2.0)
	piece.call("handle", sz, at)
	piece.call("linen", sz * Vector3(0.96, 0.6, 0.96), at + Vector3(0, 0.3, 0), false)
	piece.call("blanket", sz * Vector3(0.98 if not along_x else 0.62, 0.3, 0.62 if not along_x else 0.98), at + Vector3(0.3 if along_x else 0, 0.42, 0.0 if along_x else 0.3), false)
	piece.call("linen", Vector3(0.4, 0.12, 0.6) if along_x else Vector3(0.6, 0.12, 0.4), at + (Vector3(-0.7, 0.48, 0) if along_x else Vector3(0, 0.48, -0.7)), false)
	var head := Vector3(0.08, 0.9, sz.z) if along_x else Vector3(sz.x, 0.9, 0.08)
	piece.call("handle", head, at + (Vector3(-sz.x / 2, 0, 0) if along_x else Vector3(0, 0, -sz.z / 2)))


## A window on a wall facing along `axis` ("x" or "z"), `out` = +1 or -1.
static func _window(b: Surfaces.Builder, at: Vector3, axis: String, out: float, clear := true) -> void:
	var w := 1.0
	var h := 1.35
	var t := 0.12
	var s := func(along: float, up: float, thick: float) -> Vector3:
		return Vector3(thick, up, along) if axis == "x" else Vector3(along, up, thick)
	var o := func(along: float, up: float) -> Vector3:
		return at + (Vector3(0, up, along) if axis == "x" else Vector3(along, up, 0))
	_block(b, "clear_glass" if clear else "glass", null, s.call(w, h, 0.04), at)
	for a in [-1.0, 1.0]:
		_block(b, "trim", null, s.call(t, h + t * 2, 0.08), o.call(a * (w + t) / 2, 0))
	_block(b, "trim", null, s.call(w + t * 2, t, 0.08), o.call(0, (h + t) / 2))
	_block(b, "trim", null, s.call(w + t * 3, t, 0.14), o.call(0, -(h + t) / 2 + 0.015))    # sill a touch above the opening's bottom edge
	_block(b, "trim", null, s.call(t * 0.5, h, 0.06), o.call(0, 0))
	_block(b, "trim", null, s.call(w, t * 0.5, 0.06), o.call(0, 0))


static func _frame_x(b: Surfaces.Builder, at: Vector3, size: Vector2) -> void:
	var t := 0.14
	for z in [-1.0, 1.0]:
		_block(b, "trim", null, Vector3(0.05, size.y, t), at + Vector3(0, 0, z * (size.x - t) / 2))
	_block(b, "trim", null, Vector3(0.05, t, size.x), at + Vector3(0, (size.y - t) / 2, 0))


## The silo: shiny galvanized steel on a concrete footing, banded, with a
## domed cap and a ladder up the side facing the barn.
static func _silo(b: Surfaces.Builder, solid: StaticBody3D) -> void:
	var r := 2.6
	var h := 13.0
	b.cylinder("concrete", r + 0.3, 0.5, SILO)
	_block(b, "concrete", null, Vector3((r + 0.3) * 2, 0.02, (r + 0.3) * 2), SILO + Vector3(0, 0.49, 0))
	b.cylinder("silo_metal", r, h, SILO + Vector3(0, 0.5, 0))
	for y in [3.5, 6.5, 9.5, 12.5]:
		b.cylinder("silo_metal", r + 0.04, 0.1, SILO + Vector3(0, y, 0))
	b.dome("silo_metal", r + 0.08, 1.7, SILO + Vector3(0, 0.5 + h, 0))
	var lx := SILO.x - r - 0.18
	for z in [-0.24, 0.24]:
		_block(b, "silo_metal", null, Vector3(0.06, h - 1.0, 0.06), Vector3(lx, 1.0 + (h - 1.0) / 2, SILO.z + z))
	var y := 1.2
	while y < h:
		_block(b, "silo_metal", null, Vector3(0.05, 0.05, 0.5), Vector3(lx, y, SILO.z))
		y += 0.4
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r + 0.3
	cyl.height = h + 2.0
	cs.shape = cyl
	cs.position = SILO + Vector3(0, cyl.height / 2, 0)
	solid.add_child(cs)


## A solid box for one scenery prop. The lasso stops at it.
static func prop_body(kind: String, xf: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_PROPS
	body.collision_mask = 0
	body.transform = xf
	body.set_meta("prop", kind)
	var cs := CollisionShape3D.new()
	cs.shape = Props.shape(kind)
	cs.position.y = Props.size(kind).y / 2
	body.add_child(cs)
	return body


static func _block(b: Surfaces.Builder, surface: String, body: StaticBody3D, s: Vector3, at: Vector3, basis := Basis()) -> void:
	b.box(surface, s, at, basis)
	if body:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = s
		cs.shape = box
		cs.transform = Transform3D(basis, at)
		body.add_child(cs)


## Godot's Compatibility renderer draws a shadow-casting sun in its own
## pass and adds it to the picture after conversion to screen colours, which
## overshoots: lit surfaces came out ~1.4x brighter on screen with shadows
## on. With these two, sunlit grass matches the no-shadow picture while
## shade (inside the barn, under the eaves) reads as shade: less fill light,
## a little more sun. Measured with ?ambient= and ?sunscale= (DESIGN 9.3b).
const SHADOW_SUN_SCALE := 0.45
const SHADOW_AMBIENT := 0.4


static var shadow_split := 1      # one shadow split: looks the same, draws less (?splits=2)


## Night at the Barn is always night (owner, 2026-11-28): a dark sky with
## stars and a moon, dim cool moonlight (no shadows: cheaper too), warm bulbs
## in the barn and a porch light, the house lit inside. Farmers carry
## flashlights (Player). ?day brings back the sunny farm (pictures, checks).
static var night := true
const NIGHT_AMBIENT := 0.025         # what farmers see by: shapes against the sky, little more (the flashlight matters)
const HIDER_AMBIENT := 0.18          # hiders know the farm: a little more
static var _env: Environment


static func environment(root: Node3D, shadows := true, sun_scale := -1.0, ambient := -1.0) -> void:
	if night:
		_night(root)
		return
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.36, 0.6, 0.9)
	sky_mat.sky_horizon_color = Color(0.72, 0.84, 0.95)
	sky_mat.ground_horizon_color = Color(0.56, 0.66, 0.46)
	sky_mat.ground_bottom_color = Color(0.5, 0.45, 0.4)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Mostly warm-neutral fill with a little sky: pure sky light is blue, and
	# turns straw in the shade olive green.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.86, 0.82, 0.76)
	env.ambient_light_sky_contribution = 0.3
	env.ambient_light_energy = 0.62
	if shadows:
		env.ambient_light_energy = ambient if ambient >= 0.0 else SHADOW_AMBIENT
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
	sun.light_energy = 0.85
	if shadows:
		sun.light_energy *= sun_scale if sun_scale >= 0.0 else SHADOW_SUN_SCALE
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = shadows
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if shadow_split == 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 1.5
	root.add_child(sun)


static func _night(root: Node3D) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.015, 0.025, 0.07)
	sky_mat.sky_horizon_color = Color(0.06, 0.08, 0.16)
	sky_mat.ground_horizon_color = Color(0.04, 0.05, 0.07)
	sky_mat.ground_bottom_color = Color(0.01, 0.01, 0.02)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.52, 0.75)
	env.ambient_light_energy = NIGHT_AMBIENT
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation = Vector3(deg_to_rad(-38), deg_to_rad(-140), 0)
	moon.light_energy = 0.06
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.shadow_enabled = false
	root.add_child(moon)
	root.add_child(_sky_lights(Basis.from_euler(moon.rotation) * Vector3.BACK))   # the light shines along -Z: the moon is behind it
	# Warm bulbs hanging in the barn, a lamp over each barn door and the
	# farmhouse porch light. No shadows (cheap).
	for l in [[Vector3(0, 3.7, -8.0), 7.5, 1.4], [Vector3(0, 3.7, -2.0), 7.5, 1.4], [Vector3(0, 2.6, 7.5), 6.0, 1.1],
			[Vector3(0, 5.0, 12.6), 9.0, 1.3], [Vector3(0, 5.0, -12.6), 9.0, 1.3], [HOUSE + Vector3(HOUSE_HALF.x + 0.4, 3.0, FRONT_DOOR - 1.0), 6.5, 1.2]]:
		if Props.house_lamps:
			var porch: bool = (l[0] as Vector3).x < -10.0
			lamp(root, l[0], l[1], l[2], Color(1.0, 0.8, 0.5), HOUSE_FLOOR if porch else 0.0)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		sm.radial_segments = 8
		sm.rings = 4
		bulb.mesh = sm
		bulb.material_override = _glow(Color(1.0, 0.85, 0.55))
		bulb.position = l[0]
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bulb)


## A lamp: a real light (group "lamps"), and a soft painted pool of light
## on the floor under it (group "lamp_pools") for when real lamps are off
## (Quality "phone": each real light redraws what it touches; racing
## LEARNINGS). Only one of the two shows.
static func lamp(root: Node3D, at: Vector3, reach: float, energy: float, col: Color, floor_y: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.omni_range = reach
	light.light_energy = energy
	light.light_color = col
	light.shadow_enabled = false
	light.add_to_group("lamps")
	root.add_child(light)
	var pool := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	var r := reach * 0.6
	quad.size = Vector2(r * 2, r * 2)
	pool.mesh = quad
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _pool_texture()
	m.albedo_color = Color(col.r, col.g, col.b, clampf(0.28 * energy, 0.15, 0.45))
	pool.material_override = m
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.position = Vector3(at.x, floor_y + 0.03, at.z)
	pool.visible = false
	pool.add_to_group("lamp_pools")
	root.add_child(pool)


static var _pool_tex: GradientTexture2D


static func _pool_texture() -> GradientTexture2D:
	if _pool_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.45))
		_pool_tex = GradientTexture2D.new()
		_pool_tex.gradient = g
		_pool_tex.fill = GradientTexture2D.FILL_RADIAL
		_pool_tex.fill_from = Vector2(0.5, 0.5)
		_pool_tex.fill_to = Vector2(1.0, 0.5)
		_pool_tex.width = 128
		_pool_tex.height = 128
	return _pool_tex


## How bright the night is for you: hiders see a bit more than farmers.
static func night_vision(hider: bool) -> void:
	if _env:
		_env.ambient_light_energy = HIDER_AMBIENT if hider else NIGHT_AMBIENT


static func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


## Stars on a far dome and the moon, as one unshaded mesh (one draw call).
static func _sky_lights(moon_dir: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var quad := func(centre: Vector3, size: float, col: Color) -> void:
		var n := -centre.normalized()
		var side := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized() * size
		var up := side.cross(n).normalized() * size
		var pts := [centre - side - up, centre + side - up, centre + side + up, centre - side + up]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(col)
			st.add_vertex(pts[k])
	for i in 420:
		var y := rng.randf_range(0.08, 1.0)
		var a := rng.randf() * TAU
		var r := sqrt(1.0 - y * y)
		var b := rng.randf_range(0.45, 1.0)
		quad.call(Vector3(cos(a) * r, y, sin(a) * r) * 600.0, rng.randf_range(0.9, 2.0), Color(b, b, b * rng.randf_range(0.95, 1.1)))
	# The moon: a pale disc of small quads, where the moonlight comes from.
	var c := moon_dir.normalized() * 600.0
	for i in 14:
		quad.call(c, 15.0 - i * 0.15, Color(0.92, 0.94, 1.0))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	var mi := MeshInstance3D.new()
	mi.name = "Stars"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 1000.0
	return mi


## Hiders' props come only from the scenery (design 9.2).
static func pool() -> Array:
	var out := []
	for s in scenery():
		if not out.has(s[0]):
			out.append(s[0])
	return out


## Where seeker bots wander when they have nothing to go on: one point in
## each part of the farm.
const PATROL := [
	Vector3(0, 0, 0), Vector3(-2.8, 0, -6.0), Vector3(-3.5, 0, 8.0), Vector3(1.5, 0, 6.5),
	Vector3(2.5, 0, -7.0), Vector3(-2.0, LOFT_Y, 8.0), Vector3(3.0, LOFT_Y, 9.5), Vector3(0, 0, 17.0),
	Vector3(0, 0, -17.0), Vector3(-11.5, 0, 4.0), Vector3(9.5, 0, -12.0), Vector3(5.0, 0, 15.0),
	# The farmhouse: by the fire, the kitchen, both bedrooms.
	Vector3(-19.5, 0.3, 0.0), Vector3(-23.2, 0.3, 5.0), Vector3(-22.0, 0.3, 8.3), Vector3(-17.8, 0.3, 7.6),
	# Round the edges: by the combine, along the driveway, the far corners.
	Vector3(-8.0, 0, -21.5), Vector3(4.0, 0, -27.0), Vector3(0, 0, 27.0),
	Vector3(26.0, 0, 26.0), Vector3(-26.0, 0, -26.0), Vector3(27.0, 0, -5.0),
]


## A walkable map for bots, baked from the barn's solid shapes and scenery
## (stalls, tractor, bales are obstacles; the ramp leads to the loft).
static func navigation(root: Node3D) -> NavigationRegion3D:
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.3         # 1.2 m house doorways stay open (0.6 m clear)
	nm.agent_height = 1.65        # whole cells (0.15 m)
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	nm.cell_size = 0.15
	nm.cell_height = 0.15
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = LAYER_WORLD | LAYER_PROPS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = "nav"
	nm.filter_baking_aabb = AABB(Vector3(-35, -1, -35), Vector3(70, 8, 70))
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("hideseek: walkable map baked in %d ms" % (Time.get_ticks_msec() - t0))
	var region := NavigationRegion3D.new()
	region.name = "Nav"
	region.navigation_mesh = nm
	root.add_child(region)
	var map := region.get_navigation_map()
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	return region


## Places a hider bot with prop `kind` could sit: the hand-placed spots,
## plus beside (and for stackable props, on top of) every scenery copy of
## the same prop: hiding next to something just like you. The caller checks
## each is free.
static func hiding_places(kind: String) -> Array:
	var out := []
	for sp in SPOTS:
		if sp[0] == kind:
			out.append(spot_transform(sp))
	var sz := Props.size(kind)
	var stackable := kind in ["bale", "crate", "tire"]
	for s in scenery():
		if s[0] != kind:
			continue
		var xf: Transform3D = s[1]
		if Props.leans(kind):
			for d in [-0.55, 0.55]:
				out.append(Transform3D(xf.basis, xf.origin + xf.basis.x * d))
			continue
		for off in [xf.basis.x * (sz.x + 0.06), -xf.basis.x * (sz.x + 0.06), xf.basis.z * (sz.z + 0.06), -xf.basis.z * (sz.z + 0.06)]:
			out.append(Transform3D(xf.basis, xf.origin + Vector3(off.x, 0, off.z)))
		if stackable:
			out.append(Transform3D(xf.basis, xf.origin + Vector3(0, sz.y, 0)))
	return out
