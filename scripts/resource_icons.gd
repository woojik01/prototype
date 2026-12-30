class_name ResourceIcons
extends RefCounted

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")


static func draw_resource(canvas: CanvasItem, at: Vector2, resource_id: String, color: Color, icon_scale: float = 1.0) -> void:
	var s := maxf(icon_scale, 0.1)
	match resource_id:
		ResourceCatalogScript.ICE:
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -7) * s, at + Vector2(6, 0) * s,
				at + Vector2(0, 7) * s, at + Vector2(-6, 0) * s,
			]), color)
			canvas.draw_line(at + Vector2(0, -6) * s, at + Vector2(0, 6) * s, Color(1, 1, 1, 0.55), maxf(1.0, s))
		ResourceCatalogScript.METHANE:
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(-6, 5) * s, at + Vector2(-5, -4) * s,
				at + Vector2(1, -7) * s, at + Vector2(7, -2) * s,
				at + Vector2(5, 6) * s,
			]), color)
			canvas.draw_circle(at + Vector2(1, -1) * s, 2.2 * s, color.lightened(0.45))
		ResourceCatalogScript.SILICATE:
			for offset in [-4.0, 0.0, 4.0]:
				canvas.draw_colored_polygon(PackedVector2Array([
					at + Vector2(offset - 2, 6) * s, at + Vector2(offset - 1, -2) * s,
					at + Vector2(offset + 1, -7 - absf(offset) * 0.4) * s,
					at + Vector2(offset + 2, 6) * s,
				]), color)
			canvas.draw_line(at + Vector2(-5, 5) * s, at + Vector2(5, 5) * s, color.lightened(0.45), maxf(1.0, s))
		ResourceCatalogScript.SULFUR:
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -8) * s, at + Vector2(6, -2) * s,
				at + Vector2(4, 6) * s, at + Vector2(-4, 6) * s,
				at + Vector2(-6, -2) * s,
			]), color)
			canvas.draw_circle(at + Vector2(0, -1) * s, 2.0 * s, color.lightened(0.55))
		ResourceCatalogScript.CRYSTAL:
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -8) * s, at + Vector2(6, -3) * s,
				at + Vector2(4, 7) * s, at + Vector2(-4, 7) * s,
				at + Vector2(-6, -3) * s,
			]), color)
			canvas.draw_line(at + Vector2(-4, -3) * s, at + Vector2(4, -3) * s, color.lightened(0.55), maxf(1.0, s))
			canvas.draw_line(at + Vector2(0, -7) * s, at + Vector2(0, 6) * s, Color(1, 1, 1, 0.5), maxf(1.0, s * 0.6))
		ResourceCatalogScript.EXIUM:
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -9) * s, at + Vector2(7, -1) * s,
				at + Vector2(3, 8) * s, at + Vector2(-5, 6) * s,
				at + Vector2(-8, -2) * s,
			]), color)
			canvas.draw_polyline(PackedVector2Array([
				at + Vector2(0, -9) * s, at + Vector2(0, 5) * s,
				at + Vector2(7, -1) * s,
			]), color.lightened(0.45), maxf(1.0, s))
		_:
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(-7, 6) * s, at + Vector2(-5, -5) * s,
				at + Vector2(4, -7) * s, at + Vector2(8, 5) * s,
			]), color.darkened(0.25))
			canvas.draw_line(at + Vector2(-3, -3) * s, at + Vector2(4, 3) * s, color.lightened(0.25), maxf(1.0, s * 0.5))


static func draw_result(canvas: CanvasItem, at: Vector2, stat_id: String, color: Color, icon_scale: float = 1.0) -> void:
	var s := maxf(icon_scale, 0.1)
	match stat_id:
		"oxygen":
			canvas.draw_circle(at, 14.0 * s, Color(color, 0.20))
			canvas.draw_arc(at, 14.0 * s, 0.0, TAU, 32, color, maxf(1.5, 2.0 * s))
			canvas.draw_circle(at + Vector2(5, -5) * s, 4.0 * s, color.lightened(0.35))
			canvas.draw_circle(at + Vector2(-6, 5) * s, 3.0 * s, Color(color.lightened(0.20), 0.75))
		"drive":
			canvas.draw_arc(at, 14.0 * s, 0.0, TAU, 32, color, maxf(1.5, 2.0 * s))
			canvas.draw_arc(at, 8.0 * s, 0.0, TAU, 24, Color(color, 0.55), maxf(1.0, 1.5 * s))
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -10) * s, at + Vector2(5, 0) * s,
				at + Vector2(0, 10) * s, at + Vector2(-5, 0) * s,
			]), color.lightened(0.25))
		"fuel":
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -16) * s, at + Vector2(10, -2) * s,
				at + Vector2(7, 9) * s, at + Vector2(0, 15) * s,
				at + Vector2(-7, 9) * s, at + Vector2(-10, -2) * s,
			]), color)
			canvas.draw_polyline(PackedVector2Array([
				at + Vector2(0, -16) * s, at + Vector2(10, -2) * s,
				at + Vector2(7, 9) * s, at + Vector2(0, 15) * s,
				at + Vector2(-7, 9) * s, at + Vector2(-10, -2) * s, at + Vector2(0, -16) * s,
			]), color.darkened(0.35), maxf(1.0, 1.5 * s))
			canvas.draw_circle(at + Vector2(-3, -3) * s, 3.0 * s, Color(1, 1, 1, 0.45))
		_:
			canvas.draw_colored_polygon(PackedVector2Array([
				at + Vector2(-12, -13) * s, at + Vector2(12, -13) * s,
				at + Vector2(12, 2) * s, at + Vector2(0, 15) * s,
				at + Vector2(-12, 2) * s,
			]), color)
			canvas.draw_polyline(PackedVector2Array([
				at + Vector2(-12, -13) * s, at + Vector2(12, -13) * s,
				at + Vector2(12, 2) * s, at + Vector2(0, 15) * s,
				at + Vector2(-12, 2) * s, at + Vector2(-12, -13) * s,
			]), color.darkened(0.35), maxf(1.0, 1.5 * s))
			canvas.draw_line(at + Vector2(-6, -5) * s, at + Vector2(6, -5) * s, color.lightened(0.35), maxf(1.0, 1.5 * s))
