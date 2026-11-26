class_name CourseView
extends Node2D
## Renderer for a FlightSim: the room or city behind, the corridor between
## floor and ceiling, obstacles, wind, stamps and the paper plane. Obstacles
## and the plane are drawn from the same rectangles, circles and box the rules
## collide with.
##
## The whole height of the corridor is always on screen; the camera only
## scrolls sideways, with the plane held a quarter of the way in from the left.

var sim: FlightSim
var paper: Dictionary = {}
var trail: Dictionary = {}
var view_size: Vector2 = Vector2(390, 844)
var unit: float = 1.0
var clock: float = 0.0
var fx: Burst
## Interpolated plane position: x = distance, y = altitude.
var draw_at: Vector2 = Vector2.ZERO
## Screen px kept clear above and below the corridor (HUD, fold button).
var reserve_top: float = 96.0
var reserve_bottom: float = 104.0
## Where the plane sits on screen, as a fraction of the width.
var plane_at: float = 0.24
var floor_y: float = 0.0
var ceiling_y: float = 0.0

var _back: Node2D
var _world: Node2D
var _height: float = 700.0
var _trail_pts: Array[Vector2] = []
var _shake_left: float = 0.0
var _shake_time: float = 0.3
var _shake_strength: float = 0.0
var _offset: Vector2 = Vector2.ZERO
var _dead_clock: float = 0.0
var _dead_at: Vector2 = Vector2.ZERO
var _fold_pop: float = 0.0
var _pitch: float = 0.0


func _init() -> void:
	_back = Node2D.new()
	_back.name = "Back"
	_back.draw.connect(_draw_back)
	add_child(_back)
	_world = Node2D.new()
	_world.name = "World"
	_world.draw.connect(_draw_world)
	add_child(_world)
	fx = Burst.new()
	fx.name = "Fx"
	_world.add_child(fx)


func setup(p_sim: FlightSim, p_paper: Dictionary, p_trail: Dictionary) -> void:
	sim = p_sim
	paper = p_paper
	trail = p_trail
	_height = float(sim.t["world_height"])
	draw_at = Vector2(sim.x, sim.alt)
	_trail_pts.clear()
	_dead_clock = 0.0
	_fold_pop = 0.0
	_pitch = 0.0
	fx.clear()
	set_view_size(view_size, reserve_top, reserve_bottom)


func set_view_size(sz: Vector2, top: float, bottom: float) -> void:
	view_size = sz
	reserve_top = top
	reserve_bottom = bottom
	var min_w := 500.0
	if sim != null:
		min_w = float(sim.t["min_view_width"])
	var room := maxf(120.0, sz.y - top - bottom)
	unit = minf(sz.x / min_w, room / _height)
	var spare := room - _height * unit
	floor_y = sz.y - bottom - spare * 0.5
	ceiling_y = floor_y - _height * unit
	_apply_camera()


## World x at the left edge of the screen.
func left_x() -> float:
	return draw_at.x - view_size.x * plane_at / unit


## Screen position of a world point (x = distance, y = altitude).
func world_to_screen(p: Vector2) -> Vector2:
	return Vector2((p.x - left_x()) * unit, floor_y - p.y * unit) + _offset


## A world point in the coordinates particles are emitted in.
func fx_at(p: Vector2) -> Vector2:
	return Vector2(p.x, -p.y)


func shake(strength: float, secs: float = 0.3) -> void:
	_shake_strength = strength
	_shake_time = secs
	_shake_left = secs


## The crisp snap when the paper refolds.
func fold_pop() -> void:
	_fold_pop = 1.0


func update_view(delta: float, alpha: float, prev: Vector2) -> void:
	if sim == null:
		return
	clock += delta
	draw_at = prev.lerp(Vector2(sim.x, sim.alt), alpha)
	if sim.dead:
		if _dead_clock == 0.0:
			_dead_at = draw_at
		_dead_clock += delta
	_fold_pop = maxf(0.0, _fold_pop - delta * 4.5)
	_pitch = lerpf(_pitch, clampf(sim.va / 420.0, -0.16, 0.16), 1.0 - exp(-delta * 14.0))
	if _trail_pts.is_empty() or _trail_pts[_trail_pts.size() - 1].distance_to(draw_at) > 9.0:
		_trail_pts.append(draw_at)
		if _trail_pts.size() > 30:
			_trail_pts.remove_at(0)
	_shake_left = maxf(0.0, _shake_left - delta)
	_offset = Fx.shake_offset(_shake_left, _shake_time, _shake_strength)
	_apply_camera()
	_back.queue_redraw()
	_world.queue_redraw()


func _apply_camera() -> void:
	_world.scale = Vector2(unit, unit)
	_world.position = Vector2(-left_x() * unit, floor_y) + _offset
	_back.position = _offset


# ---- scenery ------------------------------------------------------------------------
## Stretches of one motif across the screen: [{motif, x0, x1}] in screen px.
func _regions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var left := left_x()
	var right := left + view_size.x / unit
	var i0 := sim.course.index_at(left)
	var i1 := sim.course.index_at(right)
	for seg in sim.course.window(i0, i1):
		var motif := str(seg["motif"])
		var x0 := (float(seg["x0"]) - left) * unit
		var x1 := (float(seg["x1"]) - left) * unit
		if not out.is_empty() and str(out[out.size() - 1]["motif"]) == motif:
			out[out.size() - 1]["x1"] = x1
		else:
			out.append({"motif": motif, "x0": x0, "x1": x1})
	if not out.is_empty():
		out[0]["x0"] = minf(float(out[0]["x0"]), -40.0)
		out[out.size() - 1]["x1"] = maxf(float(out[out.size() - 1]["x1"]), view_size.x + 40.0)
	return out


func _draw_back() -> void:
	if sim == null:
		return
	var regions := _regions()
	for r in regions:
		var x0 := maxf(float(r["x0"]), -40.0)
		var x1 := minf(float(r["x1"]), view_size.x + 40.0)
		if x1 <= x0:
			continue
		if str(r["motif"]) == "city":
			_draw_city(x0, x1)
		else:
			_draw_living(x0, x1)
	# where the room ends and the city begins: a tall open window frame
	for k in range(1, regions.size()):
		var bx := float(regions[k]["x0"])
		var indoors_left := str(regions[k - 1]["motif"]) == "living"
		var side := -1.0 if indoors_left else 1.0
		_back.draw_colored_polygon(PackedVector2Array([Vector2(bx, ceiling_y), Vector2(bx + side * 46.0 * unit, ceiling_y), Vector2(bx + side * 16.0 * unit, floor_y), Vector2(bx, floor_y)]), Color("E9B98A"))
		_back.draw_rect(Rect2(bx - 9.0 * unit, ceiling_y, 18.0 * unit, floor_y - ceiling_y), Pal.PAPER)
		_back.draw_line(Vector2(bx - 9.0 * unit, ceiling_y), Vector2(bx - 9.0 * unit, floor_y), Draw.alpha(Pal.INK, 0.5), 2.0)
		_back.draw_line(Vector2(bx + 9.0 * unit, ceiling_y), Vector2(bx + 9.0 * unit, floor_y), Draw.alpha(Pal.INK, 0.5), 2.0)
	# the two lines that matter: the ceiling stops the plane, the floor ends the flight
	_back.draw_line(Vector2(-40.0, ceiling_y), Vector2(view_size.x + 40.0, ceiling_y), Pal.INK, 3.0)
	_back.draw_line(Vector2(-40.0, floor_y), Vector2(view_size.x + 40.0, floor_y), Pal.INK, 3.0)


## Screen x of things on a background layer that scrolls at `parallax` of the course speed.
func _layer_first(parallax: float, spacing: float) -> int:
	return int(floor(left_x() * parallax / spacing)) - 1


func _layer_x(parallax: float, layer_x: float) -> float:
	return (layer_x - left_x() * parallax) * unit


func _draw_living(x0: float, x1: float) -> void:
	var d := _back
	var u := unit
	d.draw_rect(Rect2(x0, ceiling_y, x1 - x0, floor_y - ceiling_y), Color("E8DFC8"))
	# wallpaper stripes
	var n0 := _layer_first(0.6, 96.0)
	for n in range(n0, n0 + int(view_size.x / u / 96.0) + 4):
		var sx := _layer_x(0.6, float(n) * 96.0)
		if sx >= x0 and sx + 34.0 * u <= x1:
			d.draw_rect(Rect2(sx, ceiling_y, 34.0 * u, floor_y - ceiling_y), Color("E2D8BE"))
	# things on the wall: picture frames, a window, a shelf of books (all flat against the wall, none on the floor)
	var m0 := _layer_first(0.6, 300.0)
	for n in range(m0, m0 + int(view_size.x / u / 300.0) + 4):
		var kind := int(PaperArt.hash01(n, 11) * 3.0)
		var w := (88.0 + 50.0 * PaperArt.hash01(n, 12)) * u
		var h := (70.0 + 44.0 * PaperArt.hash01(n, 13)) * u
		var sx2 := _layer_x(0.6, float(n) * 300.0 + 60.0 * PaperArt.hash01(n, 14))
		var sy := floor_y - (300.0 + 240.0 * PaperArt.hash01(n, 15)) * u
		if sx2 < x0 + 6.0 or sx2 + w > x1 - 6.0:
			continue
		if kind == 0:  # framed picture
			d.draw_rect(Rect2(sx2, sy, w, h), Color("CFC2A2"))
			d.draw_rect(Rect2(sx2 + 7.0 * u, sy + 7.0 * u, w - 14.0 * u, h - 14.0 * u), Color("DCE5E6"))
			d.draw_colored_polygon(PackedVector2Array([Vector2(sx2 + 7.0 * u, sy + h - 7.0 * u), Vector2(sx2 + w * 0.4, sy + h * 0.45), Vector2(sx2 + w * 0.7, sy + h - 7.0 * u)]), Color("C5D3D8"))
		elif kind == 1:  # window with a blind
			d.draw_rect(Rect2(sx2, sy, w, h * 1.2), Color("F4EFE0"))
			d.draw_rect(Rect2(sx2 + 6.0 * u, sy + 6.0 * u, w - 12.0 * u, h * 1.2 - 12.0 * u), Color("D6E6EE"))
			d.draw_rect(Rect2(sx2 + w * 0.5 - 2.0 * u, sy, 4.0 * u, h * 1.2), Color("F4EFE0"))
			d.draw_rect(Rect2(sx2 + 6.0 * u, sy + 6.0 * u, w - 12.0 * u, h * 0.3), Color("EBD9BD"))
		else:  # wall shelf with books
			d.draw_rect(Rect2(sx2, sy + h * 0.6, w, 7.0 * u), Color("C8BA98"))
			var bx := sx2 + 6.0 * u
			var k := 0
			while bx < sx2 + w - 16.0 * u:
				var bw := (9.0 + 7.0 * PaperArt.hash01(n * 7 + k, 16)) * u
				var bh := (30.0 + 16.0 * PaperArt.hash01(n * 7 + k, 17)) * u
				var cols := [Color("D5C9AC"), Color("C3D0D6"), Color("E3CDB0"), Color("CDBFA1")]
				d.draw_rect(Rect2(bx, sy + h * 0.6 - bh, bw, bh), cols[k % cols.size()])
				bx += bw + 2.0 * u
				k += 1
	# ceiling above, floorboards below
	d.draw_rect(Rect2(x0, -40.0, x1 - x0, ceiling_y + 40.0), Color("CFC3A6"))
	d.draw_rect(Rect2(x0, ceiling_y - 9.0 * u, x1 - x0, 9.0 * u), Pal.PAPER)
	d.draw_rect(Rect2(x0, floor_y, x1 - x0, view_size.y - floor_y + 40.0), Color("B58556"))
	d.draw_rect(Rect2(x0, floor_y, x1 - x0, 7.0 * u), Color("C99A6A"))
	var p0 := _layer_first(1.0, 150.0)
	for n in range(p0, p0 + int(view_size.x / u / 150.0) + 4):
		var px := _layer_x(1.0, float(n) * 150.0)
		if px > x0 and px < x1:
			d.draw_line(Vector2(px, floor_y + 7.0 * u), Vector2(px - 26.0 * u, view_size.y + 40.0), Color("9C6F45"), 2.0)


func _draw_city(x0: float, x1: float) -> void:
	var d := _back
	var u := unit
	Draw.v_gradient(d, Rect2(x0, ceiling_y, x1 - x0, floor_y - ceiling_y), [Color("BCD8EA"), Color("E4F0F7")])
	# far and near skyline: pale, flat and low, so it never reads as something to dodge
	for layer in [[0.22, 170.0, Color("C4D9E7"), 250.0, 21], [0.5, 130.0, Color("AFC9DB"), 160.0, 22]]:
		var par: float = layer[0]
		var spacing: float = layer[1]
		var n0 := _layer_first(par, spacing)
		for n in range(n0, n0 + int(view_size.x / u / spacing) + 4):
			var sx := _layer_x(par, float(n) * spacing)
			var w := spacing * (0.62 + 0.3 * PaperArt.hash01(n, int(layer[4]))) * u
			var h := (60.0 + float(layer[3]) * PaperArt.hash01(n, int(layer[4]) + 3)) * u
			if sx >= x0 and sx + w <= x1:
				d.draw_rect(Rect2(sx, floor_y - h, w, h), layer[2])
	# clouds drifting high up
	var c0 := _layer_first(0.12, 260.0)
	for n in range(c0, c0 + int(view_size.x / u / 260.0) + 4):
		var cx := _layer_x(0.12, float(n) * 260.0 + 90.0 * PaperArt.hash01(n, 31))
		var cy := ceiling_y + (70.0 + 170.0 * PaperArt.hash01(n, 32)) * u
		if cx - 60.0 * u >= x0 and cx + 60.0 * u <= x1:
			for k in 3:
				Draw.ellipse(d, Vector2(cx + (float(k) - 1.0) * 30.0 * u, cy + (4.0 if k != 1 else -6.0) * u), Vector2(34.0, 15.0) * u, Draw.alpha(Pal.PAPER, 0.8))
	# cloud bank above (the plane cannot climb through it), rooftops below
	d.draw_rect(Rect2(x0, -40.0, x1 - x0, ceiling_y + 40.0), Pal.PAPER)
	var s0 := _layer_first(1.0, 44.0)
	for n in range(s0, s0 + int(view_size.x / u / 44.0) + 4):
		var bx := _layer_x(1.0, float(n) * 44.0)
		if bx - 26.0 * u >= x0 and bx + 26.0 * u <= x1:
			d.draw_circle(Vector2(bx, ceiling_y - 4.0 * u), (22.0 + 6.0 * PaperArt.hash01(n, 33)) * u, Pal.PAPER)
	d.draw_rect(Rect2(x0, floor_y, x1 - x0, view_size.y - floor_y + 40.0), Color("3A4A5C"))
	d.draw_rect(Rect2(x0, floor_y, x1 - x0, 7.0 * u), Color("5C7088"))
	var r0 := _layer_first(1.0, 210.0)
	for n in range(r0, r0 + int(view_size.x / u / 210.0) + 4):
		var rx := _layer_x(1.0, float(n) * 210.0 + 40.0)
		if rx > x0 and rx + 70.0 * u < x1:
			d.draw_rect(Rect2(rx, floor_y + 22.0 * u, 70.0 * u, 14.0 * u), Color("4A5C70"))


# ---- the course and the plane ---------------------------------------------------------
func _draw_world() -> void:
	if sim == null:
		return
	var d := _world
	var reduced := App.reduced_motion()
	var left := left_x()
	var right := left + view_size.x / unit
	var segs := sim.course.window(sim.course.index_at(left), sim.course.index_at(right))
	for seg in segs:
		for w in seg["winds"]:
			PaperArt.wind(d, Rect2(float(w["x0"]), -_height, float(w["x1"]) - float(w["x0"]), _height), str(w["kind"]), clock, reduced)
	for seg in segs:
		var motif := str(seg["motif"])
		for o in seg["obstacles"]:
			var rect: Rect2 = o["rect"]
			if rect.end.x < left - 10.0 or rect.position.x > right + 10.0:
				continue
			var on_canvas := Rect2(rect.position.x, -rect.end.y, rect.size.x, rect.size.y)
			var seed_value := int(seg["i"]) * 9 + int(str(o["uid"]).get_slice(":o", 1))
			match str(o["kind"]):
				"stack":
					PaperArt.stack(d, on_canvas, motif, seed_value)
				"hanger":
					PaperArt.hanger(d, on_canvas, motif, seed_value)
				"floater":
					var c: Vector2 = o["pos"]
					PaperArt.floater(d, Vector2(c.x, -c.y), float(o["r"]), motif)
		for s in seg["stamps"]:
			if sim.is_stamp_taken(str(s["uid"])):
				continue
			var p: Vector2 = s["pos"]
			var bob := 0.0 if reduced else sin(clock * 3.0 + p.x * 0.05) * 3.0
			PaperArt.stamp(d, Vector2(p.x, -p.y + bob), 24.0, 0.12)
	_draw_trail(d)
	if sim.dead:
		# the crumpled plane drops to the floor
		var fall := minf(_dead_at.y - 9.0, 0.5 * 1400.0 * _dead_clock * _dead_clock)
		PaperArt.crumple(d, Vector2(_dead_at.x + minf(_dead_clock, 0.6) * 40.0, -(_dead_at.y - fall)), 15.0, _dead_clock * 7.0, paper)
		return
	var half := sim.half_size()
	var at := Vector2(draw_at.x, -draw_at.y)
	# its shadow on the floor shows how high it is
	var near := clampf(1.0 - draw_at.y / _height, 0.0, 1.0)
	Draw.ellipse(d, Vector2(at.x, -2.0), Vector2(half.x * (0.7 + 0.5 * near), 3.0 + 2.0 * near), Draw.alpha(Pal.INK, 0.12 + 0.2 * near))
	var alpha := 1.0
	if sim.invulnerable > 0.0:  # recovering from a bump: see-through, and it cannot be hit
		alpha = 0.55 if reduced else 0.4 + 0.3 * absf(sin(clock * 16.0))
	var order: Array = sim.t["form_order"]
	PaperArt.plane(d, at, half, str(order[sim.prev_form_i]), sim.form_id(), sim.fold_progress, paper, _pitch, alpha)
	if _fold_pop > 0.0 and not reduced:
		var grow := (1.0 - _fold_pop) * 22.0
		d.draw_rect(Rect2(at - half - Vector2(grow, grow), half * 2.0 + Vector2(grow, grow) * 2.0), Draw.alpha(Pal.PAPER, _fold_pop * 0.8), false, 2.5)
	if sim.stalled:
		var wob := 0.0 if reduced else sin(clock * 20.0) * 2.0
		for k in 3:
			d.draw_line(at + Vector2(-half.x - 8.0 - float(k) * 7.0, -half.y + wob), at + Vector2(-half.x - 14.0 - float(k) * 7.0, -half.y - 12.0 - wob), Draw.alpha(Pal.DANGER, 0.9), 2.5, true)


func _draw_trail(d: CanvasItem) -> void:
	var style := str(trail.get("style", "none"))
	if style == "none" or _trail_pts.size() < 3 or sim.dead:
		return
	var color := Color(str(trail.get("color", "F9F5E9")))
	var n := _trail_pts.size()
	if style == "dots":
		for i in range(0, n - 2, 2):
			var p := _trail_pts[i]
			d.draw_circle(Vector2(p.x, -p.y), 2.6, Draw.alpha(color, 0.85 * float(i) / float(n)))
	else:
		for i in range(1, n - 1):
			var a := _trail_pts[i - 1]
			var b := _trail_pts[i]
			var k := float(i) / float(n)
			d.draw_line(Vector2(a.x, -a.y), Vector2(b.x, -b.y), Draw.alpha(color, 0.9 * k), 1.5 + 5.0 * k, true)
