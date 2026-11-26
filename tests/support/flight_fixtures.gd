class_name FlightFixtures
extends RefCounted
## Shared builders for the Folding Flight tests.


static func tuning() -> Dictionary:
	GameData.ensure_loaded()
	return GameData.tuning


static func forms() -> Array[String]:
	var out: Array[String] = []
	for id in tuning()["form_order"]:
		out.append(str(id))
	return out


## A hand-built course from pieces in the segments.json format (after them: empty air).
static func course(pieces: Array = []) -> CourseGen:
	return CourseGen.synthetic(tuning(), pieces)


## An authored piece from segments.json, optionally pinned to a centre height.
static func piece(id: String, centre: float = -1.0) -> Dictionary:
	GameData.ensure_loaded()
	var p: Dictionary = (GameData.segments["pieces"][id] as Dictionary).duplicate(true)
	p["id"] = id
	if centre >= 0.0:
		p["centre"] = centre
	return p


static func gate(x: float, gap: float, centre: float = 350.0, w: float = 60.0, length: float = 900.0) -> Dictionary:
	return {"len": length, "centre": centre, "gates": [{"x": x, "w": w, "gap": gap}]}


## A flight already settled in level flight in the given form: no launch glide, no pruning.
static func sim_in(c: CourseGen, form: String = "glider") -> FlightSim:
	var s := FlightSim.new(tuning(), c, 0)
	s.pruning = false
	s.launch_left = 0.0
	set_form(s, form)
	return s


static func set_form(s: FlightSim, form: String) -> void:
	s.form_i = (tuning()["form_order"] as Array).find(form)
	s.prev_form_i = s.form_i
	s.fold_progress = 1.0
	s.fold_cooldown = 0.0


## As if the plane had already flown the whole speed ramp.
static func at_top_speed(s: FlightSim) -> void:
	s.start_x = s.x - float(tuning()["speed_ramp_distance"])


static func step(s: FlightSim, ticks: int) -> void:
	for i in ticks:
		s.step()


static func step_until(s: FlightSim, cond: Callable, max_ticks: int = 3000) -> int:
	for i in max_ticks:
		if cond.call():
			return i
		s.step()
	return max_ticks if cond.call() else -1


## Keeps the plane near `target` for `ticks` with simple thumb work.
static func hold_level(s: FlightSim, target: float, ticks: int) -> void:
	for i in ticks:
		s.set_hold(s.alt + s.va * 0.1 < target)
		s.step()


## Flies with the reference pilot until `cond` is true, the plane is down, or `max_ticks` pass.
static func fly(bot: FlightAutopilot, cond: Callable, max_ticks: int = 20000) -> int:
	for i in max_ticks:
		if bot.sim.dead or cond.call():
			return i
		bot.act()
		bot.sim.step()
	return max_ticks


static func count_events(s: FlightSim, type: String) -> int:
	var n := 0
	for e in s.events:
		if str(e["type"]) == type:
			n += 1
	return n


static func last_event(s: FlightSim, type: String) -> Dictionary:
	for k in range(s.events.size() - 1, -1, -1):
		if str(s.events[k]["type"]) == type:
			return s.events[k]
	return {}
