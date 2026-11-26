class_name FlightSim
extends RefCounted
## One Folding Flight run as a deterministic fixed-step simulation (no nodes).
##
## Blueprint subsystems as plain methods:
##   FlightMotor     -> _fly (hold to climb, release to sink; stall when too slow)
##   PaperFormStats  -> form() / half_size() (speed, climb, sink, turn, wind, size)
##   FormSwitcher    -> fold(), with a short cooldown
##   WindField       -> wind_at()
##   TrickDetector   -> _detect_tricks (close shave, thread the needle, floor skim, soar)
##   StampAlbum      -> stamps collected here are banked by Progress

const DT := 1.0 / 60.0
const MAX_EVENTS := 128

var t: Dictionary
var course: CourseGen

var x: float = 0.0             ## distance flown, px
var alt: float = 0.0           ## height above the floor, px
var va: float = 0.0            ## vertical speed from the wings, + is up
var forward: float = 0.0       ## forward speed this tick
var holding: bool = false
var form_i: int = 0
var prev_form_i: int = 0
var fold_cooldown: float = 0.0
var fold_progress: float = 1.0 ## 0 = just folded, 1 = settled
var folds: int = 0
var stalled: bool = false
var wind_kind: String = ""     ## the wind the plane is in ("" = still air)
var launch_left: float = 0.0   ## level glide after the throw, until the first press
var practice: bool = false     ## first flight: every bump is forgiven
var bounces_left: int = 0      ## assist: soft bumps still forgiven this flight
var bounces_used: int = 0
var invulnerable: float = 0.0
var dead: bool = false
var death_reason: String = ""  ## ground | stack | hanger | floater
var death_form: String = ""
var game_overs: int = 0
var time: float = 0.0
var tick: int = 0

var start_x: float = 0.0
var meters: int = 0
var score: int = 0
var stamps: int = 0
var trick_points: int = 0
var tricks: int = 0
var combo: int = 0
var best_combo: int = 0
var combo_left: float = 0.0
var max_segment: int = 0
var events: Array[Dictionary] = []
var pruning: bool = true
## The plane's position as one value (x = distance, y = altitude), for tools that expect one.
var pos: Vector2:
	get:
		return Vector2(x, alt)

var _order: Array = []
var _taken: Dictionary = {}
var _passed: Dictionary = {}
var _clearance: Dictionary = {}
var _skim: float = 0.0
var _skim_armed: bool = true
var _soar: float = 0.0
var _soared: Dictionary = {}
var _wind_uid: String = ""


func _init(tuning: Dictionary, p_course: CourseGen, start_segment: int = 0) -> void:
	t = tuning
	course = p_course
	_order = t["form_order"]
	place_in(start_segment)
	start_x = 0.0
	max_segment = start_segment
	_track()


## Throws the plane level into the start of segment `index`, unfolded to the first form.
func place_in(index: int) -> void:
	var seg := course.segment(index)
	x = float(seg["x0"])
	alt = float(t["start_alt"]) if index <= 0 else float(course.segment(index - 1)["exit"])
	va = 0.0
	holding = false
	form_i = 0
	prev_form_i = 0
	fold_cooldown = 0.0
	fold_progress = 1.0
	stalled = false
	wind_kind = ""
	_wind_uid = ""
	invulnerable = 0.0
	launch_left = float(t["launch_glide"])
	forward = base_speed() * float(form()["speed"])


func form_id() -> String:
	return str(_order[form_i])


func form() -> Dictionary:
	return t["forms"][_order[form_i]]


func next_form_id() -> String:
	return str(_order[(form_i + 1) % _order.size()])


func base_speed() -> float:
	var k := clampf((x - start_x) / float(t["speed_ramp_distance"]), 0.0, 1.0)
	return lerpf(float(t["base_speed_start"]), float(t["base_speed_end"]), k)


## Half-size of the plane right now. It morphs with the fold, so what is drawn is what can hit.
func half_size() -> Vector2:
	var now := Vector2(float(form()["half_w"]), float(form()["half_h"]))
	if fold_progress >= 1.0:
		return now
	var before: Dictionary = t["forms"][_order[prev_form_i]]
	return Vector2(float(before["half_w"]), float(before["half_h"])).lerp(now, fold_progress)


func plane_box() -> Rect2:
	var half := half_size()
	return Rect2(x - half.x, alt - half.y, half.x * 2.0, half.y * 2.0)


func multiplier() -> int:
	return clampi(combo, 1, int(t["combo_cap"]))


func segment_index() -> int:
	return course.index_at(x)


func _near() -> Array[Dictionary]:
	var i := course.index_at(x)
	return course.window(i - 1, i + 1)


## WindField: the push of the air at distance px, before the fold's wind factor
## (x = along the flight, y = upwards). Winds blow through the whole height.
func wind_at(px: float) -> Vector2:
	var push := Vector2.ZERO
	for seg in _near():
		for w in seg["winds"]:
			if px >= float(w["x0"]) and px <= float(w["x1"]):
				push += w["push"]
	return push


# ---- input ------------------------------------------------------------------------
func set_hold(on: bool) -> void:
	holding = on
	if on:
		launch_left = 0.0


## FormSwitcher: cycle to the next fold. Refused during the short cooldown. Returns true if it folded.
func fold() -> bool:
	if dead:
		return false
	if fold_cooldown > 0.000001:
		_emit("fold_denied")
		return false
	prev_form_i = form_i
	form_i = (form_i + 1) % _order.size()
	fold_cooldown = float(t["fold_cooldown"])
	fold_progress = 0.0
	folds += 1
	_emit("fold", {"from": str(_order[prev_form_i]), "to": form_id()})
	return true


# ---- stepping -----------------------------------------------------------------------
func step(dt: float = DT) -> void:
	if dead:
		return
	time += dt
	tick += 1
	fold_cooldown = maxf(0.0, fold_cooldown - dt)
	fold_progress = minf(1.0, fold_progress + dt / float(t["fold_time"]))
	invulnerable = maxf(0.0, invulnerable - dt)
	combo_left = maxf(0.0, combo_left - dt)
	if combo_left <= 0.0:
		combo = 0
	_fly(dt)
	_collide()
	if dead:
		return
	_collect()
	_detect_tricks(dt)
	_track()


## FlightMotor.
func _fly(dt: float) -> void:
	var f := form()
	var zone := _zone_at(x)
	var kind := str(zone.get("kind", ""))
	if str(zone.get("uid", "")) != _wind_uid:
		_wind_uid = str(zone.get("uid", ""))
		wind_kind = kind
		if not kind.is_empty():
			_emit("wind", {"kind": kind})
	var wind := wind_at(x) * float(f["wind"])
	var was_stalled := stalled
	forward = maxf(float(t["min_forward_speed"]), base_speed() * float(f["speed"]) + wind.x)
	stalled = forward < float(t["stall_speed"])
	if stalled != was_stalled:
		_emit("stall" if stalled else "recover")
	var want := float(f["climb"]) if holding else -float(f["sink"])
	if launch_left > 0.0:
		launch_left = maxf(0.0, launch_left - dt)
		want = 0.0
	va = move_toward(va, want, float(f["turn"]) * dt)
	var rise := va + wind.y
	if stalled:
		rise -= float(t["stall_sink"])  # too slow to stay up: holding on only climbs weakly
	alt += rise * dt
	x += forward * dt
	var top := float(t["world_height"]) - half_size().y - float(t["ceiling_margin"])
	if alt > top:  # the ceiling only stops the climb; it is not a crash
		alt = top
		va = minf(va, 0.0)


func _zone_at(px: float) -> Dictionary:
	for seg in _near():
		for w in seg["winds"]:
			if px >= float(w["x0"]) and px <= float(w["x1"]):
				return w
	return {}


func _collide() -> void:
	var box := plane_box()
	var hit: Dictionary = {}
	for seg in _near():
		for o in seg["obstacles"]:
			var rect: Rect2 = o["rect"]
			if rect.position.x > box.end.x or rect.end.x < box.position.x:
				continue
			var gap := clearance_to(o, box)
			var uid := str(o["uid"])
			_clearance[uid] = minf(float(_clearance.get(uid, 9999.0)), gap)
			if gap <= 0.0 and hit.is_empty():
				hit = o
	if box.position.y <= 0.0:
		_impact("ground", {})
	elif not hit.is_empty():
		_impact(str(hit["kind"]), hit)


## Gap between the plane's box and an obstacle it is level with in x (<= 0 when they touch).
static func clearance_to(o: Dictionary, box: Rect2) -> float:
	if str(o["kind"]) == "floater":
		var c: Vector2 = o["pos"]
		var nearest := Vector2(clampf(c.x, box.position.x, box.end.x), clampf(c.y, box.position.y, box.end.y))
		return nearest.distance_to(c) - float(o["r"])
	var rect: Rect2 = o["rect"]
	if box.position.y >= rect.end.y:
		return box.position.y - rect.end.y
	if box.end.y <= rect.position.y:
		return rect.position.y - box.end.y
	return 0.0


## A soft impact is a touch of the floor, a bump into a floater, or clipping the
## edge of a stack or hanger (the middle of the plane is still in the open).
func is_soft(kind: String, o: Dictionary) -> bool:
	if kind == "ground" or kind == "floater":
		return true
	var rect: Rect2 = o["rect"]
	return alt <= rect.position.y or alt >= rect.end.y


func _impact(kind: String, o: Dictionary) -> void:
	if invulnerable > 0.0:
		if kind == "ground":
			alt = half_size().y + 1.0
			va = maxf(va, 0.0)
		else:
			invulnerable = maxf(invulnerable, DT * 2.0)  # stays a ghost until it is back in clear air
		return
	var soft := is_soft(kind, o)
	if practice or (soft and bounces_left > 0):
		if not practice:
			bounces_left -= 1
		bounces_used += 1
		invulnerable = float(t["bounce_invulnerable"])
		combo = 0
		combo_left = 0.0
		launch_left = 0.0
		var up := true
		if kind == "ground":
			alt = half_size().y + 1.0
		elif kind == "floater":
			up = alt >= (o["pos"] as Vector2).y
		else:
			up = alt >= (o["rect"] as Rect2).get_center().y
		va = float(t["bounce_speed"]) * (1.0 if up else -1.0)
		_emit("bounce", {"kind": kind, "left": bounces_left, "free": practice})
		return
	dead = true
	game_overs += 1
	death_reason = kind
	death_form = form_id()
	_emit("die", {"reason": kind, "soft": soft})


func _collect() -> void:
	var reach := float(t["stamp_radius"]) + half_size().x * 0.5
	var here := Vector2(x, alt)
	for seg in _near():
		for s in seg["stamps"]:
			var uid := str(s["uid"])
			if not _taken.has(uid) and (s["pos"] as Vector2).distance_squared_to(here) <= reach * reach:
				_taken[uid] = true
				stamps += 1
				_emit("stamp", {"at": s["pos"], "uid": uid})


func is_stamp_taken(uid: String) -> bool:
	return _taken.has(uid)


## TrickDetector.
func _detect_tricks(dt: float) -> void:
	var half := half_size()
	var rear := x - half.x
	for seg in _near():
		# close shave: clear an obstacle with only a sliver to spare
		for o in seg["obstacles"]:
			var uid := str(o["uid"])
			if not _passed.has(uid) and rear > (o["rect"] as Rect2).end.x:
				_passed[uid] = true
				var gap := float(_clearance.get(uid, 9999.0))
				_clearance.erase(uid)
				if gap > 0.0 and gap <= float(t["close_shave_px"]):
					_trick("close_shave", Vector2((o["rect"] as Rect2).end.x, alt))
		# thread the needle: fly through a narrow gate
		for g in seg["gates"]:
			var gid := str(g["uid"])
			if not _passed.has(gid) and rear > float(g["x1"]):
				_passed[gid] = true
				if float(g["gap"]) <= float(t["thread_gap_px"]) and alt > float(g["lo"]) and alt < float(g["hi"]) and invulnerable <= 0.0:
					_trick("thread", Vector2(float(g["x1"]), alt))
	# soar: ride rising air as the glider
	if wind_kind == "updraft" and form_id() == "glider" and not _soared.has(_wind_uid):
		_soar += dt
		if _soar >= float(t["soar_seconds"]):
			_soared[_wind_uid] = true
			_soar = 0.0
			_trick("soar", Vector2(x, alt))
	elif wind_kind != "updraft":
		_soar = 0.0
	# floor skim: hold a line just above the floor
	if alt - half.y <= float(t["skim_px"]) and invulnerable <= 0.0:
		if _skim_armed:
			_skim += dt
			if _skim >= float(t["skim_seconds"]):
				_skim = 0.0
				_skim_armed = false
				_trick("skim", Vector2(x, alt))
	else:
		_skim = 0.0
		_skim_armed = true
	if _passed.size() > 160:
		_forget_old()


func _forget_old() -> void:
	var keep_from := course.index_at(x) - 1
	for store in [_passed, _taken, _soared, _clearance]:
		for key in (store as Dictionary).keys():
			if int(str(key).get_slice(":", 0)) < keep_from:
				(store as Dictionary).erase(key)


func _trick(kind: String, at: Vector2) -> void:
	combo = mini(combo + 1, int(t["combo_cap"])) if combo_left > 0.0 else 1
	best_combo = maxi(best_combo, combo)
	combo_left = float(t["combo_window"])
	var points := int(t["score"][kind]) * combo
	trick_points += points
	tricks += 1
	_emit("trick", {"kind": kind, "points": points, "combo": combo, "at": at})


func _track() -> void:
	meters = int((x - start_x) / float(t["px_per_meter"]))
	score = meters * int(t["score"]["per_meter"]) + trick_points + stamps * int(t["score"]["stamp"])
	var i := course.index_at(x)
	if i > max_segment:
		max_segment = i
		var seg := course.segment(i)
		_emit("segment", {"index": i, "id": str(seg["id"]), "form": str(seg["form"]), "hint": bool(seg["hint"]),
			"motif": str(seg["motif"]), "new_motif": str(seg["motif"]) != str(course.segment(i - 1)["motif"])})
		if pruning:
			course.prune(i - 2)


func _emit(type: String, extra: Dictionary = {}) -> void:
	var e := {"type": type, "pos": Vector2(x, alt), "tick": tick}
	for k in extra:
		e[k] = extra[k]
	events.append(e)
	if events.size() > MAX_EVENTS:
		events.remove_at(0)


# ---- checkpoints (resume after the app was closed) ---------------------------------------
func checkpoint() -> Dictionary:
	return {"segment": max_segment, "meters": meters, "stamps": stamps, "trick_points": trick_points, "tricks": tricks,
		"best_combo": best_combo, "folds": folds, "bounces_left": bounces_left}


## Restores the counters after starting in the checkpoint's segment; the fold state always starts clean.
func apply_checkpoint(cp: Dictionary) -> void:
	stamps = int(cp.get("stamps", 0))
	trick_points = int(cp.get("trick_points", 0))
	tricks = int(cp.get("tricks", 0))
	best_combo = int(cp.get("best_combo", 0))
	folds = int(cp.get("folds", 0))
	bounces_left = clampi(int(cp.get("bounces_left", 0)), 0, int(t["assist_bounces"]))
	start_x = x - float(int(cp.get("meters", 0))) * float(t["px_per_meter"])
	combo = 0
	combo_left = 0.0
	_track()
