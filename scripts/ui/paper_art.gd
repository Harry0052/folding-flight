class_name PaperArt
extends RefCounted
## Drawing routines shared by the course view, the HUD and the menus: the paper
## plane in its three folds, obstacles, stamps and wind. Everything is drawn in
## canvas coordinates (y down). Obstacles fill exactly the rectangle or circle
## the rules collide with, and the plane fills exactly its hitbox.

## Plane outlines in unit coordinates: x 1 = nose, -1 = tail; y 1 = top, -1 = bottom.
## Every fold touches all four sides of its box and has the same number of
## points, so one fold can morph into the next.
const SHAPES := {
	"glider": {
		"wing": [Vector2(1.0, -0.15), Vector2(-0.75, 1.0), Vector2(-1.0, 0.3), Vector2(-0.55, -0.1)],
		"body": [Vector2(1.0, -0.15), Vector2(-0.55, -0.1), Vector2(-0.85, -1.0), Vector2(0.2, -0.7)],
	},
	"dart": {
		"wing": [Vector2(1.0, 0.0), Vector2(-1.0, 1.0), Vector2(-0.88, 0.25), Vector2(-0.6, 0.0)],
		"body": [Vector2(1.0, 0.0), Vector2(-0.6, 0.0), Vector2(-0.95, -1.0), Vector2(0.05, -0.55)],
	},
	"stunt": {
		"wing": [Vector2(1.0, -0.2), Vector2(-0.7, 1.0), Vector2(-1.0, 0.15), Vector2(-0.45, -0.15)],
		"body": [Vector2(1.0, -0.2), Vector2(-0.45, -0.15), Vector2(-0.8, -1.0), Vector2(0.3, -0.8)],
	},
}
const INK := Color("273340")


static func hash01(i: int, salt: int) -> float:
	var h: int = (i * 374761393 + salt * 668265263) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float((h ^ (h >> 16)) & 0xFFFF) / 65536.0


## Canvas points of one part of the plane, k of the way from fold `a` to fold `b`, filling the box `half` around the origin.
static func plane_part(part: String, a: String, b: String, k: float, half: Vector2) -> PackedVector2Array:
	var from: Array = SHAPES[a][part]
	var to: Array = SHAPES[b][part]
	var out := PackedVector2Array()
	for i in from.size():
		var p: Vector2 = (from[i] as Vector2).lerp(to[i], k)
		out.append(Vector2(p.x * half.x, -p.y * half.y))
	return out


## The paper plane, centred on `at` and filling the box `half`. `k` is the fold
## progress from fold `a` to fold `b`; `pitch` tilts the nose (radians, + is up).
static func plane(ci: CanvasItem, at: Vector2, half: Vector2, a: String, b: String, k: float, paper: Dictionary, pitch: float = 0.0, alpha: float = 1.0) -> void:
	var top := Draw.alpha(Color(str(paper.get("top", "F9F5E9"))), alpha)
	var under := Draw.alpha(Color(str(paper.get("under", "D5CDB8"))), alpha)
	var mark := Draw.alpha(Color(str(paper.get("mark", "407DB0"))), alpha)
	var ink := Draw.alpha(INK, alpha)
	var wing := plane_part("wing", a, b, k, half)
	var body := plane_part("body", a, b, k, half)
	ci.draw_set_transform(at, -pitch, Vector2.ONE)
	ci.draw_colored_polygon(body, under)
	ci.draw_colored_polygon(wing, top)
	# the pattern of the paper: a stripe along the wing
	var m0 := wing[0].lerp(wing[1], 0.42).lerp(wing[3], 0.3)
	var m1 := wing[0].lerp(wing[1], 0.78).lerp(wing[2], 0.35)
	ci.draw_line(m0, m1, mark, maxf(1.5, half.y * 0.22), true)
	# the centre crease
	ci.draw_line(wing[0], wing[3], Draw.alpha(INK, 0.35 * alpha), 1.2, true)
	var w := 1.8
	body.append(body[0])
	wing.append(wing[0])
	ci.draw_polyline(body, ink, w, true)
	ci.draw_polyline(wing, ink, w, true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A plane silhouette for buttons and badges: `size` is the width of the glider, the other folds keep their proportions.
static func form_icon(ci: CanvasItem, at: Vector2, size: float, form: String, paper: Dictionary = {}, alpha: float = 1.0) -> void:
	GameData.ensure_loaded()
	var widest := 1.0
	for id in GameData.tuning["forms"]:
		widest = maxf(widest, float(GameData.tuning["forms"][id]["half_w"]))
	var f: Dictionary = GameData.form(form)
	var s := size * 0.5 / widest
	# icons exaggerate the height a little so the slim dart still reads
	var half := Vector2(float(f["half_w"]) * s, maxf(float(f["half_h"]) * s, size * 0.11))
	plane(ci, at, half, form, form, 1.0, paper, 0.0, alpha)


## A crumpled ball of paper (the plane after a crash).
static func crumple(ci: CanvasItem, at: Vector2, r: float, spin: float, paper: Dictionary) -> void:
	var top := Color(str(paper.get("top", "F9F5E9")))
	var under := Color(str(paper.get("under", "D5CDB8")))
	var pts := PackedVector2Array()
	for i in 9:
		var ang := spin + TAU * float(i) / 9.0
		pts.append(at + Vector2(cos(ang), sin(ang)) * r * (0.72 + 0.28 * hash01(i, 5)))
	ci.draw_colored_polygon(pts, top)
	for i in 3:
		ci.draw_colored_polygon(PackedVector2Array([at, pts[i * 3], pts[i * 3 + 1]]), under)
	pts.append(pts[0])
	ci.draw_polyline(pts, INK, 1.8, true)


# ---- obstacles --------------------------------------------------------------------
## A stack standing on the floor: a pile of books indoors, a building outdoors.
static func stack(ci: CanvasItem, rect: Rect2, motif: String, seed_value: int) -> void:
	if motif == "city":
		ci.draw_rect(rect, Color("2D5B84"))
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x * 0.22, rect.size.y), Color("407DB0"))
		# windows, a seeded few lit
		var cols := maxi(2, int(rect.size.x / 20.0))
		var cell := rect.size.x / float(cols)
		var rows := int((rect.size.y - 22.0) / 26.0)
		for r in rows:
			for c in cols:
				var lit := hash01(seed_value * 31 + r * 7 + c, 3) < 0.4
				ci.draw_rect(Rect2(rect.position.x + cell * (float(c) + 0.25), rect.position.y + 18.0 + float(r) * 26.0, cell * 0.5, 13.0), Color("F2A55A") if lit else Color("8FB6D6"))
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 7.0), Color("F9F5E9"))
	else:
		# books, biggest at the bottom; every book spans the full width so the pile is as solid as it looks
		var colors := [Color("407DB0"), Color("F2A55A"), Color("C9BFA4"), Color("3A4A5C"), Color("8FB6D6"), Color("D98A45")]
		var y := rect.end.y
		var k := 0
		while y > rect.position.y + 0.5:
			var h := minf(18.0 + 12.0 * hash01(seed_value * 13 + k, 1), y - rect.position.y)
			if y - h - rect.position.y < 9.0:
				h = y - rect.position.y
			var col: Color = colors[int(hash01(seed_value * 17 + k, 2) * colors.size()) % colors.size()]
			var book := Rect2(rect.position.x, y - h, rect.size.x, h)
			ci.draw_rect(book, col)
			ci.draw_rect(Rect2(book.position.x, book.position.y, book.size.x, 3.0), Draw.lighten(col, 0.25))
			# a paper label on the spine and the edge of the pages
			if h > 14.0:
				ci.draw_rect(Rect2(book.position.x + book.size.x * 0.56, book.position.y + h * 0.3, book.size.x * 0.26, h * 0.4), Draw.alpha(Color("F9F5E9"), 0.85))
			ci.draw_line(Vector2(book.position.x, book.end.y), Vector2(book.end.x, book.end.y), Draw.alpha(INK, 0.55), 1.5)
			y -= h
			k += 1
	_outline(ci, rect)


## A piece hanging from the ceiling: a paper banner indoors, a crane girder outdoors.
static func hanger(ci: CanvasItem, rect: Rect2, motif: String, seed_value: int) -> void:
	if motif == "city":
		ci.draw_rect(rect, Color("3A4A5C"))
		var step := rect.size.x
		var y := rect.position.y
		while y < rect.end.y - 16.0:
			var y1 := minf(y + step, rect.end.y - 16.0)
			ci.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y1), Color("8FB6D6"), 3.0, true)
			ci.draw_line(Vector2(rect.end.x, y), Vector2(rect.position.x, y1), Color("8FB6D6"), 3.0, true)
			ci.draw_line(Vector2(rect.position.x, y1), Vector2(rect.end.x, y1), Color("8FB6D6"), 3.0)
			y = y1
		# the load at the bottom, striped so it reads as "keep clear"
		var bar := Rect2(rect.position.x, rect.end.y - 16.0, rect.size.x, 16.0)
		ci.draw_rect(bar, Color("F2A55A"))
		var n := maxi(2, int(rect.size.x / 16.0))
		for i in n:
			if i % 2 == 0:
				ci.draw_rect(Rect2(bar.position.x + bar.size.x * float(i) / float(n), bar.position.y, bar.size.x / float(n), 16.0), INK)
	else:
		var base := Color("D98A45") if seed_value % 2 == 0 else Color("407DB0")
		ci.draw_rect(rect, base)
		# pennants pointing down
		var step2 := 30.0
		var y2 := rect.position.y + 6.0
		var row := 0
		while y2 < rect.end.y - 22.0:
			var tip := minf(y2 + step2 * 0.7, rect.end.y - 14.0)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(rect.position.x + 4.0, y2), Vector2(rect.end.x - 4.0, y2), Vector2(rect.get_center().x, tip)]),
				Draw.lighten(base, 0.3) if row % 2 == 0 else Color("F9F5E9"))
			y2 += step2
			row += 1
		ci.draw_rect(Rect2(rect.position.x, rect.end.y - 10.0, rect.size.x, 10.0), Color("3A4A5C"))
	_outline(ci, rect)


## A hovering piece: a paper lantern indoors, a balloon outdoors.
static func floater(ci: CanvasItem, c: Vector2, r: float, motif: String) -> void:
	if motif == "city":
		ci.draw_circle(c, r, Color("F9F5E9"))
		Draw.ellipse(ci, c, Vector2(r * 0.45, r), Color("407DB0"))
		Draw.ellipse(ci, c, Vector2(r * 0.16, r), Color("F9F5E9"))
	else:
		ci.draw_circle(c, r, Color("F2A55A"))
		Draw.ellipse(ci, c, Vector2(r * 0.62, r), Color("F7C083"))
		Draw.ellipse(ci, c, Vector2(r * 0.24, r), Color("F2A55A"))
		ci.draw_rect(Rect2(c.x - r * 0.3, c.y - r, r * 0.6, r * 0.2), Color("3A4A5C"))
		ci.draw_rect(Rect2(c.x - r * 0.3, c.y + r * 0.8, r * 0.6, r * 0.2), Color("3A4A5C"))
	ci.draw_arc(c, r - 1.2, 0.0, TAU, 40, INK, 2.6, true)


static func _outline(ci: CanvasItem, rect: Rect2) -> void:
	ci.draw_rect(Rect2(rect.position + Vector2(1.3, 1.3), rect.size - Vector2(2.6, 2.6)), INK, false, 2.6)


# ---- pickups, wind, icons ------------------------------------------------------------
## A destination stamp: a little perforated square.
static func stamp(ci: CanvasItem, c: Vector2, size: float, tilt: float = 0.12, alpha: float = 1.0) -> void:
	var h := size * 0.5
	ci.draw_set_transform(c, tilt, Vector2.ONE)
	ci.draw_rect(Rect2(-h, -h, size, size), Draw.alpha(Color("F9F5E9"), alpha))
	var notch := size / 5.0
	for i in 5:  # the perforated edge
		var o := -h + notch * (float(i) + 0.5)
		for p in [Vector2(o, -h), Vector2(o, h), Vector2(-h, o), Vector2(h, o)]:
			ci.draw_circle(p, notch * 0.24, Draw.alpha(INK, 0.5 * alpha))
	ci.draw_rect(Rect2(-h * 0.68, -h * 0.68, size * 0.68, size * 0.68), Draw.alpha(Color("F2A55A"), alpha))
	# a tiny paper plane on it
	ci.draw_colored_polygon(PackedVector2Array([Vector2(h * 0.48, -h * 0.05), Vector2(-h * 0.42, -h * 0.4), Vector2(-h * 0.2, 0.0), Vector2(-h * 0.42, h * 0.38)]), Draw.alpha(Color("F9F5E9"), alpha))
	ci.draw_rect(Rect2(-h, -h, size, size), Draw.alpha(INK, 0.8 * alpha), false, 1.4)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Streaks showing a wind zone. rect = the zone on the canvas.
static func wind(ci: CanvasItem, rect: Rect2, kind: String, clock: float, reduced: bool) -> void:
	var up := kind == "updraft"
	var tint := Color("F2A55A") if up else Color("407DB0")
	ci.draw_rect(rect, Draw.alpha(tint, 0.10))
	var edge := Draw.alpha(tint, 0.45)
	Draw.dashed_line(ci, rect.position, Vector2(rect.position.x, rect.end.y), edge, 2.0, 10.0, 8.0)
	Draw.dashed_line(ci, Vector2(rect.end.x, rect.position.y), rect.end, edge, 2.0, 10.0, 8.0)
	var col := Draw.alpha(Color("F9F5E9"), 0.75)
	var t := 0.0 if reduced else clock
	if up:
		var cols := maxi(2, int(rect.size.x / 64.0))
		for c in cols:
			var x := rect.position.x + rect.size.x * (float(c) + 0.5) / float(cols)
			for k in 7:
				var y := rect.end.y - fposmod(float(k) * 107.0 + float(c) * 41.0 + t * 150.0, rect.size.y)
				ci.draw_polyline(PackedVector2Array([Vector2(x - 11.0, y + 9.0), Vector2(x, y), Vector2(x + 11.0, y + 9.0)]), col, 3.0, true)
	else:
		var rows := maxi(3, int(rect.size.y / 74.0))
		for r in rows:
			var y2 := rect.position.y + rect.size.y * (float(r) + 0.5) / float(rows)
			for k in 4:
				var x2 := rect.end.x - fposmod(float(k) * 151.0 + float(r) * 67.0 + t * 230.0, rect.size.x)
				var x1 := minf(x2 + 46.0, rect.end.x)
				if x1 - x2 > 12.0:
					ci.draw_line(Vector2(x2, y2), Vector2(x1, y2), col, 3.0, true)
					ci.draw_polyline(PackedVector2Array([Vector2(x2 + 9.0, y2 - 8.0), Vector2(x2, y2), Vector2(x2 + 9.0, y2 + 8.0)]), col, 3.0, true)


## Small wind symbol for the HUD: three streaks (headwind) or chevrons (rising air).
static func wind_icon(ci: CanvasItem, c: Vector2, size: float, kind: String, color: Color) -> void:
	var s := size * 0.5
	if kind == "updraft":
		for k in 2:
			var y := c.y + s * (0.55 - float(k) * 0.75)
			ci.draw_polyline(PackedVector2Array([Vector2(c.x - s * 0.7, y), Vector2(c.x, y - s * 0.6), Vector2(c.x + s * 0.7, y)]), color, 2.6, true)
	else:
		for k in 3:
			var y2 := c.y + s * (float(k) - 1.0) * 0.6
			var inset := s * (0.0 if k == 1 else 0.35)
			ci.draw_line(Vector2(c.x - s + inset, y2), Vector2(c.x + s, y2), color, 2.4, true)
		ci.draw_polyline(PackedVector2Array([Vector2(c.x - s * 0.45, c.y - s * 0.4), Vector2(c.x - s, c.y), Vector2(c.x - s * 0.45, c.y + s * 0.4)]), color, 2.4, true)


## A flight postcard: a tiny scene with a stamp in the corner. `earned` false draws it faded.
static func postcard(ci: CanvasItem, rect: Rect2, index: int, earned: bool) -> void:
	var skies := [Color("CFE3F0"), Color("F7D9B5"), Color("E8DFC8"), Color("B5D0E4")]
	var lands := [Color("407DB0"), Color("D98A45"), Color("7FA3BF"), Color("3A4A5C")]
	var sky: Color = skies[index % skies.size()]
	var land: Color = lands[(index / 2) % lands.size()]
	if not earned:
		sky = Color("4A5C70")
		land = Color("3A4A5C")
	Draw.rounded_rect(ci, rect, Color("F9F5E9") if earned else Color("5C7088"), 5.0)
	var inner := rect.grow(-4.0)
	ci.draw_rect(inner, sky)
	# rolling silhouette along the bottom, different on every card
	var pts := PackedVector2Array([Vector2(inner.position.x, inner.end.y)])
	var n := 6
	for i in n + 1:
		var h := inner.size.y * (0.22 + 0.3 * hash01(index * 7 + i, 4))
		pts.append(Vector2(inner.position.x + inner.size.x * float(i) / float(n), inner.end.y - h))
	pts.append(inner.end)
	ci.draw_colored_polygon(pts, land)
	var at := inner.position + Vector2(inner.size.x * (0.35 + 0.2 * hash01(index, 9)), inner.size.y * 0.36)
	if earned:
		var forms := ["glider", "dart", "stunt"]
		form_icon(ci, at, inner.size.x * 0.42, forms[index % 3], {}, 1.0)
		stamp(ci, Vector2(inner.end.x - 11.0, inner.position.y + 11.0), 15.0, 0.0)
	else:
		ci.draw_set_transform(at - Vector2(12, 12), 0.0, Vector2.ONE)
		KitIcon.paint(ci, "lock", Color("B7C2CC"))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
