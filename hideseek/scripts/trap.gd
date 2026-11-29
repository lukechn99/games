class_name Trap
## A farmer's trap on the ground (owner, 2026-11-28): a round iron plate
## with two jaws open flat and a small red light so farmers can find their
## own traps in the dark. Only farmers see traps; a hider moving close
## springs it (main.gd).

static var _mesh: ArrayMesh


static func make() -> Node3D:
	var n := Node3D.new()
	n.name = "Trap"
	var mi := MeshInstance3D.new()
	mi.mesh = _trap_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return n


static func _trap_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.24, 0.24, 0.26)
	iron.metallic = 0.6
	iron.roughness = 0.45
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.15, 0.1)
	_mesh = ArrayMesh.new()
	var plate := CylinderMesh.new()
	plate.top_radius = 0.16
	plate.bottom_radius = 0.18
	plate.height = 0.04
	plate.radial_segments = 14
	var jaw := TorusMesh.new()
	jaw.inner_radius = 0.24
	jaw.outer_radius = 0.28
	jaw.rings = 18
	jaw.ring_segments = 4
	var dot := SphereMesh.new()
	dot.radius = 0.035
	dot.height = 0.07
	dot.radial_segments = 8
	dot.rings = 4
	for part in [[plate, iron, Transform3D(Basis(), Vector3(0, 0.02, 0))], [jaw, iron, Transform3D(Basis().scaled(Vector3(1, 0.6, 1)), Vector3(0, 0.03, 0))], [dot, glow, Transform3D(Basis(), Vector3(0, 0.06, 0))]]:
		var arrays: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var xf: Transform3D = part[2]
		for i in verts.size():
			verts[i] = xf * verts[i]
			norms[i] = (xf.basis * norms[i]).normalized()
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TANGENT] = null
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_mesh.surface_set_material(_mesh.get_surface_count() - 1, part[1])
	return _mesh
