extends Control
class_name TruckMapView

# Top-down tactical map: world X -> map X, world Z -> map Y (the building is "north"/up).
# Two independent tracks:
#   red    - the 101 fire engine, from the fire station in the WEST
#   cyan   - the 108 ambulance, from City General Hospital in the EAST, and back again
const WORLD_RECT := Rect2(-60.0, -20.0, 130.0, 122.0)

var route: Array = []          # fire engine route (world Vector3 waypoints)
var amb_route: Array = []      # ambulance route, hospital end first
var office_rect: Rect2 = Rect2()
var parts: Array = []           # optional outlines inside the building: [{rect, label, color}]
var truck_pos: Vector3 = Vector3.ZERO
var truck_active: bool = false
var arrived: bool = false
var amb_pos: Vector3 = Vector3.ZERO
var amb_active: bool = false
var amb_outbound: bool = false
var pulse: float = 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(300, 285)

func _process(delta: float) -> void:
	pulse += delta * 4.0
	queue_redraw()

func _to_map(x: float, z: float) -> Vector2:
	var s = min(size.x / WORLD_RECT.size.x, size.y / WORLD_RECT.size.y)
	return Vector2((x - WORLD_RECT.position.x) * s, (z - WORLD_RECT.position.y) * s)

func _route_points(r: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in r:
		pts.append(_to_map(p.x, p.z))
	return pts

func _draw() -> void:
	var font = ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.86, 0.9, 0.84))
	for gx in range(-60, 71, 10):
		draw_line(_to_map(gx, WORLD_RECT.position.y), _to_map(gx, WORLD_RECT.end.y), Color(0, 0, 0, 0.07), 1.0)
	for gz in range(-20, 101, 10):
		draw_line(_to_map(WORLD_RECT.position.x, gz), _to_map(WORLD_RECT.end.x, gz), Color(0, 0, 0, 0.07), 1.0)

	# Track 1: fire engine (red) from the fire station
	var pts := _route_points(route)
	if pts.size() >= 2:
		draw_polyline(pts, Color(0.3, 0.3, 0.34), 9.0, true)
		draw_polyline(pts, Color(0.85, 0.1, 0.1), 3.0, true)
		draw_rect(Rect2(pts[0] + Vector2(-9, -20), Vector2(18, 16)), Color(0.85, 0.1, 0.1))
		draw_string(font, pts[0] + Vector2(-46, -22), "FIRE STATION", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.5, 0.05, 0.05))

	# Track 2: 108 ambulance (cyan / white) to and from the hospital
	var apts := _route_points(amb_route)
	if apts.size() >= 2:
		draw_polyline(apts, Color(0.3, 0.3, 0.34), 9.0, true)
		draw_polyline(apts, Color(0.2, 0.8, 0.95), 3.0, true)
		draw_polyline(apts, Color(1, 1, 1, 0.55), 1.0, true)
		var hp := apts[0] + Vector2(0, -14)
		draw_rect(Rect2(hp - Vector2(10, 10), Vector2(20, 20)), Color(0.2, 0.7, 0.35))
		draw_rect(Rect2(hp - Vector2(10, 10), Vector2(20, 20)), Color(0.05, 0.3, 0.12), false, 2.0)
		draw_string(font, hp + Vector2(-4, 5), "H", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1))
		draw_string(font, hp + Vector2(-34, -13), "CITY HOSPITAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.05, 0.3, 0.12))

	# Building
	var o_tl = _to_map(office_rect.position.x, office_rect.position.y)
	var o_br = _to_map(office_rect.end.x, office_rect.end.y)
	draw_rect(Rect2(o_tl, o_br - o_tl), Color(0.95, 0.35, 0.2, 0.85))
	draw_rect(Rect2(o_tl, o_br - o_tl), Color(0.5, 0.1, 0.05), false, 2.0)
	draw_string(font, o_tl + Vector2(2, -4), "SITE" if parts.is_empty() else "APARTMENT BLOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.5, 0.1, 0.05))
	for part in parts:
		var r: Rect2 = part.rect
		var a := _to_map(r.position.x, r.position.y)
		var b := _to_map(r.end.x, r.end.y)
		draw_rect(Rect2(a, b - a), part.color)
		draw_rect(Rect2(a, b - a), Color(0.2, 0.05, 0.02), false, 1.0)
		if part.get("out", false):                       # small parts: label beside the rectangle, not on top of it
			draw_string(font, Vector2(b.x + 4, (a.y + b.y) * 0.5 + 4), part.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.1, 0.02, 0.0))
		else:
			draw_string(font, a + Vector2(3, (b.y - a.y) * 0.5 + 4), part.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.1, 0.02, 0.0))

	# Vehicles
	if truck_active and pts.size() >= 2:
		var tp = _to_map(truck_pos.x, truck_pos.z)
		var r = 7.0 + (0.0 if arrived else 2.0 * sin(pulse))
		draw_circle(tp, r + 4.0, Color(0.9, 0.1, 0.1, 0.25))
		draw_circle(tp, r, Color(0.85, 0.05, 0.05))
		draw_circle(tp, 3.0, Color(1, 1, 1))
		draw_string(font, tp + Vector2(12, 4), "101", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.5, 0, 0))
	if amb_active and apts.size() >= 2:
		var ap := _to_map(amb_pos.x, amb_pos.z)
		draw_circle(ap, 11.0, Color(0.2, 0.8, 0.95, 0.35))
		draw_circle(ap, 8.0, Color(1, 1, 1))
		draw_rect(Rect2(ap - Vector2(1.5, 5), Vector2(3, 10)), Color(0.85, 0.05, 0.08))
		draw_rect(Rect2(ap - Vector2(5, 1.5), Vector2(10, 3)), Color(0.85, 0.05, 0.08))
		draw_string(font, ap + Vector2(12, 4), "108" + (" >H" if amb_outbound else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.0, 0.4, 0.55))

	# Legend
	draw_rect(Rect2(6, size.y - 22, 14, 4), Color(0.85, 0.1, 0.1))
	draw_string(font, Vector2(24, size.y - 16), "101 Fire", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(86, size.y - 22, 14, 4), Color(0.2, 0.8, 0.95))
	draw_string(font, Vector2(104, size.y - 16), "108 Ambulance", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 0.2, 0.2))
