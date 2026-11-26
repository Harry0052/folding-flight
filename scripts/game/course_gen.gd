class_name CourseGen
extends RefCounted
## ObstacleSpawner + the layout of the WindField: the endless course, built from
## authored set pieces (data/segments.json). Each piece is slid up or down so
## that the line into it is never more than max_line_shift from the line out of
## the piece before, so there is always a way through. Everything is a pure
## function of (seed, index).
##
## Space: x = distance flown, alt = height above the floor (0 = floor,
## world_height = ceiling).

const MOTIFS: Array[String] = ["living", "city"]

var seed_value: int
var tutorial: bool = false
var start_motif: String = "living"

var _t: Dictionary
var _data: Dictionary
var _segments: Array[Dictionary] = []
var _first: int = 0
var _fixed: Array = []


func _init(p_seed: int, tuning: Dictionary, data: Dictionary, with_tutorial: bool = false, p_start_motif: String = "living") -> void:
	seed_value = p_seed
	_t = tuning
	_data = data
	tutorial = with_tutorial
	start_motif = p_start_motif if MOTIFS.has(p_start_motif) else "living"


## A hand-built course for unit tests: `pieces` are dictionaries in the
## segments.json format, each with an optional "centre" (default: straight on
## from the piece before). After them the course is empty air.
static func synthetic(tuning: Dictionary, pieces: Array) -> CourseGen:
	var g := CourseGen.new(0, tuning, {})
	g._fixed = pieces
	return g


func rnd(index: int, salt: int) -> float:
	var h: int = ((seed_value & 0x3FFFFFFF) * 374761393 + index * 668265263 + salt * 1013904223) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


func first_index() -> int:
	return _first


func window_size() -> int:
	return _segments.size()


func segment(i: int) -> Dictionary:
	assert(i >= _first, "segment %d was already pruned" % i)
	while _first + _segments.size() <= i:
		_segments.append(_generate(_first + _segments.size()))
	return _segments[i - _first]


## Index of the segment containing distance x.
func index_at(x: float) -> int:
	var i := _first
	while x >= float(segment(i)["x1"]):
		i += 1
	return i


func prune(keep_from: int) -> void:
	while _first < keep_from and _segments.size() > 2:
		_segments.pop_front()
		_first += 1


func window(from_i: int, to_i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for j in range(maxi(_first, from_i), to_i + 1):
		out.append(segment(j))
	return out


## How many tutorial pieces lead the course.
func tutorial_count() -> int:
	return (_data.get("tutorial", []) as Array).size() if tutorial else 0


## The scenery around segment i: it changes every segments_per_motif pieces.
func motif_for(i: int) -> String:
	var k: int = maxi(0, i - tutorial_count()) / maxi(1, int(_t["segments_per_motif"]))
	return MOTIFS[(MOTIFS.find(start_motif) + k) % MOTIFS.size()]


func _generate(i: int) -> Dictionary:
	var prev: Dictionary = _segments[_segments.size() - 1] if not _segments.is_empty() else {}
	var x0 := float(prev["x1"]) if not prev.is_empty() else 0.0
	var prev_exit := float(prev["exit"]) if not prev.is_empty() else float(_t["start_alt"])
	if _data.is_empty():
		var raw: Dictionary = _fixed[i] if i < _fixed.size() else {"len": 800}
		var c := float(raw.get("centre", prev_exit - float(raw.get("entry", 0.0))))
		return build_segment(_t, raw, i, x0, c, str(raw.get("id", "piece_%d" % i if i < _fixed.size() else "air")), "living")
	var lead := tutorial_count()
	var id := str(_data["tutorial"][i]) if i < lead else _pick_piece(i, i - lead, str(prev.get("id", "")))
	var piece: Dictionary = _data["pieces"][id]
	var limits := centre_limits(_t, piece)
	# tutorial pieces come straight on; later ones are slid up or down by a seeded amount
	var shift := 0.0 if i < lead else (rnd(i, 9) * 2.0 - 1.0) * float(_t["max_line_shift"])
	var centre := clampf(prev_exit + shift - float(piece.get("entry", 0.0)), limits.x, limits.y)
	return build_segment(_t, piece, i, x0, centre, id, motif_for(i))


## Piece for the k-th segment after the tutorial: one stretch of open air, then
## weighted picks from the pool (a piece never follows itself, and harder pieces
## only appear from their `from` onwards).
func _pick_piece(i: int, k: int, prev_id: String) -> String:
	if k == 0:
		return "open"
	var pool: Array[String] = []
	var total := 0.0
	for id in _data["pool"]:
		var p: Dictionary = _data["pieces"][id]
		if k >= int(p.get("from", 0)) and str(id) != prev_id:
			pool.append(str(id))
			total += float(p.get("weight", 1))
	var roll := rnd(i, 1) * total
	for id in pool:
		roll -= float(_data["pieces"][id].get("weight", 1))
		if roll <= 0.0:
			return id
	return pool[pool.size() - 1]


## Lowest and highest centre a piece can be placed at with everything inside the
## corridor and its entry / exit lines inside the band every piece can reach.
static func centre_limits(t: Dictionary, raw: Dictionary) -> Vector2:
	var height := float(t["world_height"])
	var edge := float(t["edge_margin"])
	var line_lo := float(t["line_lo"])
	var line_hi := float(t["line_hi"])
	var lo := line_lo
	var hi := line_hi
	for key in ["entry", "exit"]:
		var dy := float(raw.get(key, 0.0))
		lo = maxf(lo, line_lo - dy)
		hi = minf(hi, line_hi - dy)
	for g in raw.get("gates", []):
		var gy := float(g.get("dy", 0.0))
		var half := float(g["gap"]) * 0.5
		lo = maxf(lo, edge + half - gy)
		hi = minf(hi, height - edge - half - gy)
	for s in raw.get("stacks", []):
		lo = maxf(lo, edge - float(s["top"]))
		hi = minf(hi, height - line_lo - float(s["top"]))
	for h in raw.get("hangers", []):
		lo = maxf(lo, line_lo - float(h["bottom"]))
		hi = minf(hi, height - edge - float(h["bottom"]))
	for f in raw.get("floaters", []):
		var fy := float(f.get("dy", 0.0))
		lo = maxf(lo, edge + float(f["r"]) - fy)
		hi = minf(hi, height - edge - float(f["r"]) - fy)
	return Vector2(lo, maxf(lo, hi))


## Turns one authored piece into world-space geometry.
##   obstacles: {uid, kind: stack|hanger|floater, rect (, pos, r)}
##   gates:     {uid, x0, x1, lo, hi, gap}
##   bands:     {x0, x1, lo, hi, two_sided}  the free height at each obstacle, in flying order
##   winds:     {uid, kind, x0, x1, push, force}
##   stamps:    {uid, pos}
static func build_segment(t: Dictionary, raw: Dictionary, index: int, x0: float, centre: float, id: String, motif: String) -> Dictionary:
	var height := float(t["world_height"])
	var obstacles: Array[Dictionary] = []
	var gates: Array[Dictionary] = []
	var bands: Array[Dictionary] = []
	for g in raw.get("gates", []):
		var gx := x0 + float(g["x"])
		var gw := float(g["w"])
		var mid := centre + float(g.get("dy", 0.0))
		var lo := mid - float(g["gap"]) * 0.5
		var hi := mid + float(g["gap"]) * 0.5
		gates.append({"uid": "%d:g%d" % [index, gates.size()], "x0": gx, "x1": gx + gw, "lo": lo, "hi": hi, "gap": float(g["gap"])})
		obstacles.append({"uid": "%d:o%d" % [index, obstacles.size()], "kind": "stack", "rect": Rect2(gx, 0.0, gw, lo)})
		obstacles.append({"uid": "%d:o%d" % [index, obstacles.size()], "kind": "hanger", "rect": Rect2(gx, hi, gw, height - hi)})
		bands.append({"x0": gx, "x1": gx + gw, "lo": lo, "hi": hi, "two_sided": true})
	for s in raw.get("stacks", []):
		var sx := x0 + float(s["x"])
		var top := centre + float(s["top"])
		obstacles.append({"uid": "%d:o%d" % [index, obstacles.size()], "kind": "stack", "rect": Rect2(sx, 0.0, float(s["w"]), top)})
		bands.append({"x0": sx, "x1": sx + float(s["w"]), "lo": top, "hi": height, "two_sided": false})
	for h in raw.get("hangers", []):
		var hx := x0 + float(h["x"])
		var bottom := centre + float(h["bottom"])
		obstacles.append({"uid": "%d:o%d" % [index, obstacles.size()], "kind": "hanger", "rect": Rect2(hx, bottom, float(h["w"]), height - bottom)})
		bands.append({"x0": hx, "x1": hx + float(h["w"]), "lo": 0.0, "hi": bottom, "two_sided": false})
	for f in raw.get("floaters", []):
		var c := Vector2(x0 + float(f["x"]), centre + float(f.get("dy", 0.0)))
		var r := float(f["r"])
		obstacles.append({"uid": "%d:o%d" % [index, obstacles.size()], "kind": "floater", "pos": c, "r": r, "rect": Rect2(c.x - r, c.y - r, r * 2.0, r * 2.0)})
		# the way past a floater is on the side the centre line is on
		if c.y >= centre:
			bands.append({"x0": c.x - r, "x1": c.x + r, "lo": 0.0, "hi": c.y - r, "two_sided": false})
		else:
			bands.append({"x0": c.x - r, "x1": c.x + r, "lo": c.y + r, "hi": height, "two_sided": false})
	bands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["x0"]) < float(b["x0"]))
	var winds: Array[Dictionary] = []
	for w in raw.get("winds", []):
		var kind := str(w["kind"])
		var force := float(w["force"])
		# push: x = along the flight, y = upwards
		var push := Vector2(-force, 0.0) if kind == "headwind" else Vector2(0.0, force)
		winds.append({"uid": "%d:w%d" % [index, winds.size()], "kind": kind, "x0": x0 + float(w["x0"]), "x1": x0 + float(w["x1"]), "push": push, "force": force})
	var stamps: Array[Dictionary] = []
	for s2 in raw.get("stamps", []):
		stamps.append({"uid": "%d:s%d" % [index, stamps.size()], "pos": Vector2(x0 + float(s2[0]), clampf(centre + float(s2[1]), 40.0, height - 40.0))})
	return {"i": index, "id": id, "x0": x0, "x1": x0 + float(raw.get("len", 800)), "centre": centre,
		"entry": centre + float(raw.get("entry", 0.0)), "exit": centre + float(raw.get("exit", 0.0)),
		"form": str(raw.get("form", "")), "hint": bool(raw.get("hint", false)), "motif": motif,
		"obstacles": obstacles, "gates": gates, "bands": bands, "winds": winds, "stamps": stamps}
