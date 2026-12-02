extends Control
class_name AarMapView

# Top-down replay map for the after-action report: the player's path (start -> end),
# the building outline and where each fire was.

var world_rect: Rect2 = Rect2(-10, -10, 20, 20)
var building_rect: Rect2 = Rect2()
var path: PackedVector3Array = PackedVector3Array()
var hazards: Array = []      # [{pos: Vector3, name: String}]

func _ready() -> void:
	custom_minimum_size = Vector2(300, 210)

func _to_map(x: float, z: float) -> Vector2:
	var s = min(size.x / world_rect.size.x, size.y / world_rect.size.y)
	var off = (size - world_rect.size * s) * 0.5
	return off + Vector2((x - world_rect.position.x) * s, (z - world_rect.position.y) * s)

func _draw() -> void:
	var font = ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.13, 0.13))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.4, 0.4, 0.4), false, 1.0)

	var a = _to_map(building_rect.position.x, building_rect.position.y)
	var b = _to_map(building_rect.end.x, building_rect.end.y)
	draw_rect(Rect2(a, b - a), Color(0.22, 0.22, 0.22))
	draw_rect(Rect2(a, b - a), Color(0.75, 0.75, 0.75), false, 2.0)

	var pts := PackedVector2Array()
	for p in path:
		pts.append(_to_map(p.x, p.z))
	if pts.size() >= 2:
		draw_polyline(pts, Color(0.35, 0.75, 1.0), 2.0, true)
		draw_circle(pts[0], 4.0, Color(0.3, 1.0, 0.4))
		draw_circle(pts[pts.size() - 1], 4.0, Color(1, 1, 1))

	for h in hazards:
		var p = _to_map(h.pos.x, h.pos.z)
		draw_circle(p, 6.0, Color(1.0, 0.4, 0.1, 0.9))
		draw_circle(p, 2.5, Color(1.0, 0.9, 0.4))

	draw_string(font, Vector2(6, 14), "PATH  (green = start, white = end, orange = fires)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 0.8, 0.8))
