class_name FlightAutopilot
extends RefCounted
## Reference pilot. It flies for the middle of each gap, leans towards the next
## one as far as the current one safely allows, and folds to the form a piece
## suggests. Used by the tests to prove every generated course can be flown, by
## the play-test bot (through real touches) and behind the menus.

var sim: FlightSim
## Fold to the form each piece suggests.
var follow_hints: bool = true
## If set, fold to this form at the start and never again.
var fixed_form: String = ""
## Spare room it keeps around the plane, px.
var margin: float = 10.0
## Go for stamps when it is safe to.
var collect: bool = false
var folds_made: int = 0
## What the pilot decided this tick (the play-test bot turns these into touches).
var want_hold: bool = false
var want_fold: bool = false


func _init(p_sim: FlightSim) -> void:
	sim = p_sim


## Call once per tick before sim.step().
func act() -> void:
	decide()
	if want_fold and sim.fold():
		folds_made += 1
	sim.set_hold(want_hold)


func decide() -> void:
	want_fold = false
	want_hold = false
	if sim.dead:
		return
	want_fold = _should_fold()
	want_hold = _should_hold(target_alt())


## The form the pilot wants right now ("" = whatever it is).
func wanted_form() -> String:
	if not fixed_form.is_empty():
		return fixed_form
	if not follow_hints:
		return ""
	return str(sim.course.segment(sim.course.index_at(sim.x))["form"])


## The next free bands the plane has not fully passed yet, in flying order.
func bands_ahead(count: int = 2) -> Array[Dictionary]:
	var rear := sim.x - sim.half_size().x
	var out: Array[Dictionary] = []
	var i := sim.course.index_at(sim.x)
	for seg in sim.course.window(i - 1, i + 2):
		for b in seg["bands"]:
			if float(b["x1"]) > rear:
				out.append(b)
				if out.size() >= count:
					return out
	return out


## Tallest the plane will be while it deals with what is ahead.
func _tall() -> float:
	var forms: Dictionary = sim.t["forms"]
	var h := sim.half_size().y
	var want := wanted_form()
	if sim.fold_progress < 1.0 or (not want.is_empty() and want != sim.form_id()):
		for id in forms:
			h = maxf(h, float(forms[id]["half_h"]))
	return h


func _safe_range(b: Dictionary, room: float) -> Vector2:
	var lo := float(b["lo"]) + room
	var hi := float(b["hi"]) - room
	if lo > hi:
		lo = (float(b["lo"]) + float(b["hi"])) * 0.5
		hi = lo
	return Vector2(lo, hi)


static func _preferred(b: Dictionary, safe: Vector2, from: float) -> float:
	return (safe.x + safe.y) * 0.5 if bool(b["two_sided"]) else clampf(from, safe.x, safe.y)


## The altitude the pilot is steering for.
func target_alt() -> float:
	var bands := bands_ahead(2)
	if bands.is_empty():
		return float(sim.course.segment(sim.course.index_at(sim.x))["exit"])
	var room := _tall() + margin
	var safe0 := _safe_range(bands[0], room)
	var want := _preferred(bands[0], safe0, sim.alt)
	if bands.size() > 1:
		# lean towards the one after, using the inner part of the room this one has
		var safe1 := _safe_range(bands[1], room)
		var next := _preferred(bands[1], safe1, want)
		var slack := (safe0.y - safe0.x) * 0.2
		want = clampf(next, safe0.x + slack, safe0.y - slack)
	if collect:
		var stamp := _next_stamp(float(bands[0]["x1"]))
		if stamp.x > 0.0:
			want = clampf(stamp.y, safe0.x, safe0.y) if stamp.x >= float(bands[0]["x0"]) - 120.0 else stamp.y
	return want


## The nearest uncollected stamp ahead that comes before `limit_x` (Vector2.ZERO if none).
func _next_stamp(limit_x: float) -> Vector2:
	var i := sim.course.index_at(sim.x)
	for seg in sim.course.window(i, i + 1):
		for s in seg["stamps"]:
			var p: Vector2 = s["pos"]
			if p.x > sim.x - 6.0 and p.x < minf(limit_x, sim.x + 260.0) and not sim.is_stamp_taken(str(s["uid"])):
				return p
	return Vector2.ZERO


## Bang-bang with the stopping distance: hold while the plane would otherwise end up below the target.
func _should_hold(target: float) -> bool:
	var f := sim.form()
	var wind := sim.wind_at(sim.x) * float(f["wind"])
	var v := sim.va + wind.y - (float(sim.t["stall_sink"]) if sim.stalled else 0.0)
	var stop := v * absf(v) / (2.0 * float(f["turn"]))
	return sim.alt + stop + v * FlightSim.DT < target


func _should_fold() -> bool:
	var want := wanted_form()
	if want.is_empty() or sim.form_id() == want or sim.fold_cooldown > 0.000001:
		return false
	# never fold where the bigger shapes on the way would not fit
	var bands := bands_ahead(1)
	if not bands.is_empty():
		var b: Dictionary = bands[0]
		var tall := 0.0
		for id in sim.t["forms"]:
			tall = maxf(tall, float(sim.t["forms"][id]["half_h"]))
		if sim.x + sim.half_size().x + 40.0 >= float(b["x0"]) and (sim.alt - float(b["lo"]) < tall + 6.0 or float(b["hi"]) - sim.alt < tall + 6.0):
			return false
	return true
