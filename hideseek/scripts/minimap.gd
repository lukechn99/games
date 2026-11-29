class_name Minimap
extends Control
## The farmers' mini map (owner, 2026-11-28): the farm from above, north
## (-z) up. Shows the farm's outline (fence, barn, farmhouse, silo, the
## combine), you as an arrow, the other farmers in their colours, your
## team's traps, and a pulsing red ring where a trap was sprung, for
## HideRules.PING_MS. Hiders don't get one.

const SIZE := 150.0            # at the smallest; it grows with the screen
var side := SIZE               # drawn size now (px)
const X0 := -32.0              # the farm's edges (world x and z)
const X1 := 32.0
const Z0 := -31.5
const Z1 := 32.5

var me := Vector3.ZERO
var yaw := 0.0
var farmers: Array = []        # [[position, colour]]
var traps: Array = []          # [position]
var pings: Array = []          # [[position, age 0..1]]
var _t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)


func _process(delta: float) -> void:
	_t += delta
	if visible:
		# About a quarter of the screen's height: readable on a phone.
		var want := clampf(get_viewport_rect().size.y * 0.27, SIZE, 280.0)
		if want != side:
			side = want
			size = Vector2(side, side)
			position = Vector2(get_parent().size.x - side - 18, 50) if get_parent() is Control else position
		queue_redraw()


## World x, z to a point on the map.
func at(p: Vector3) -> Vector2:
	return Vector2((p.x - X0) / (X1 - X0), (p.z - Z0) / (Z1 - Z0)) * side


func _rect_world(x0: float, z0: float, x1: float, z1: float) -> Rect2:
	var a := at(Vector3(x0, 0, z0))
	var b := at(Vector3(x1, 0, z1))
	return Rect2(a, b - a)


func _draw() -> void:
	var k := side / (X1 - X0)
	var u := side / SIZE           # dots and lines grow with the map
	draw_rect(Rect2(Vector2.ZERO, Vector2(side, side)), Color(0.03, 0.05, 0.08, 0.72))
	# Fence and edges.
	draw_rect(_rect_world(Boundary.WEST + 0.4, Boundary.BACK + 0.3, Boundary.EAST - 0.4, Boundary.FRONT), Color(0.85, 0.85, 0.8, 0.45), false, 1.0)
	# Buildings.
	var wall := Color(0.75, 0.32, 0.25, 0.85)
	draw_rect(_rect_world(-8.15, -12.15, 8.15, 12.15), wall)
	var h := TestBarn.HOUSE
	var hh := TestBarn.HOUSE_HALF
	draw_rect(_rect_world(h.x - hh.x, h.z - hh.y, h.x + hh.x, h.z + hh.y), Color(0.85, 0.85, 0.8, 0.8))
	draw_circle(at(TestBarn.SILO), 2.6 * k, Color(0.7, 0.72, 0.75, 0.85))
	draw_rect(_rect_world(Boundary.COMBINE.x - 2.5, Boundary.COMBINE.z - 3.6, Boundary.COMBINE.x + 2.5, Boundary.COMBINE.z + 3.9), Color(0.85, 0.66, 0.16, 0.7))
	# Sprung traps: a red ring pulsing outwards, fading over its time.
	for p in pings:
		var c: Vector2 = at(p[0])
		var fade := 1.0 - float(p[1])
		var pulse := fmod(_t * 1.6, 1.0)
		draw_arc(c, (4.0 + pulse * 10.0) * u, 0, TAU, 24, Color(1, 0.2, 0.15, fade * (1.0 - pulse)), 2.0 * u)
		draw_circle(c, 3.5 * u, Color(1, 0.2, 0.15, fade))
	# Your team's traps: small crosses.
	for p in traps:
		var c: Vector2 = at(p)
		draw_line(c - Vector2(3, 3) * u, c + Vector2(3, 3) * u, Color(1, 0.75, 0.3), 1.5 * u)
		draw_line(c - Vector2(3, -3) * u, c + Vector2(3, -3) * u, Color(1, 0.75, 0.3), 1.5 * u)
	# Other farmers, then you (an arrow pointing where you face).
	for f in farmers:
		draw_circle(at(f[0]), 3.5 * u, f[1])
		draw_arc(at(f[0]), 3.5 * u, 0, TAU, 12, Color.WHITE, 1.0)
	var c := at(me)
	var fwd := Vector2(-sin(yaw), -cos(yaw)) * u
	var across := Vector2(-fwd.y, fwd.x)
	draw_colored_polygon(PackedVector2Array([c + fwd * 7.0, c - fwd * 4.0 + across * 4.5, c - fwd * 2.0, c - fwd * 4.0 - across * 4.5]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, Vector2(side, side)), Color(1, 1, 1, 0.35), false, 1.0)
