extends TestCase
## Rules of the flight: the motor, the three folds, wind, bumps, stamps and tricks
## (blueprint T01-T05 at the simulation level; T03 and T05 are also checked in the real scene by test_flow).


func _forms() -> Array[String]:
	return FlightFixtures.forms()


## Measures one fold on its own in still air (and in rising air for the wind figure).
func _measure(form: String) -> Dictionary:
	var out := {}
	# speed: distance flown in 2 s of level flight
	var a := FlightFixtures.sim_in(FlightFixtures.course(), form)
	FlightFixtures.hold_level(a, 350.0, 120)
	out["speed"] = a.x
	# sink: height lost in 1 s with hands off, from level flight
	var b := FlightFixtures.sim_in(FlightFixtures.course(), form)
	FlightFixtures.step(b, 60)
	out["sink"] = 350.0 - b.alt
	out["glide"] = (b.x / (350.0 - b.alt))  # distance carried per px of height given up
	# climb: height gained in 1 s of holding, from level flight
	var c := FlightFixtures.sim_in(FlightFixtures.course(), form)
	c.set_hold(true)
	FlightFixtures.step(c, 15)
	out["dodge"] = c.alt - 350.0  # how far it can jink in a quarter of a second
	FlightFixtures.step(c, 45)
	out["climb"] = c.alt - 350.0
	# wind: extra height from one second in rising air, hands off
	var d := FlightFixtures.sim_in(FlightFixtures.course([{"len": 4000, "winds": [{"kind": "updraft", "x0": 0, "x1": 4000, "force": 170}]}]), form)
	FlightFixtures.step(d, 60)
	out["wind"] = d.alt - b.alt
	out["height"] = a.half_size().y * 2.0
	return out


func test_t01_each_form_has_a_measurable_trade_off() -> void:
	var m := {}
	for form in _forms():
		m[form] = _measure(form)
		var f: Dictionary = m[form]
		ok(true, "%s: %d px flown in 2 s, sinks %d px/s, glide %.2f, jinks %d px in 0.25 s, climbs %d px/s, +%d px/s in rising air, %d px tall" % [
			form, int(f["speed"]), int(f["sink"]), float(f["glide"]), int(f["dodge"]), int(f["climb"]), int(f["wind"]), int(f["height"])])
	var g: Dictionary = m["glider"]
	var d: Dictionary = m["dart"]
	var s: Dictionary = m["stunt"]
	# speed: the dart is clearly fastest, the glider clearly slowest
	gt(float(d["speed"]), float(s["speed"]) * 1.15, "speed: the dart (%d px) beats the stunt plane (%d px) by more than 15%%" % [int(d["speed"]), int(s["speed"])])
	gt(float(s["speed"]), float(g["speed"]) * 1.15, "speed: the stunt plane (%d px) beats the glider (%d px) by more than 15%%" % [int(s["speed"]), int(g["speed"])])
	# lift: the glider gives up the least height and carries furthest for it
	lt(float(g["sink"]), float(d["sink"]) * 0.7, "lift: the glider sinks (%d px/s) far slower than the dart (%d px/s)" % [int(g["sink"]), int(d["sink"])])
	lt(float(d["sink"]), float(s["sink"]) * 0.8, "lift: the dart sinks (%d px/s) slower than the stunt plane (%d px/s)" % [int(d["sink"]), int(s["sink"])])
	gt(float(g["glide"]), float(d["glide"]) * 1.15, "lift: the glider glides furthest per px of height (%.2f vs %.2f)" % [float(g["glide"]), float(d["glide"])])
	gt(float(g["wind"]), float(s["wind"]) * 1.3, "lift: rising air carries the glider most (%d vs %d px/s)" % [int(g["wind"]), int(s["wind"])])
	gt(float(s["wind"]), float(d["wind"]) * 1.3, "and the dart least (%d px/s)" % int(d["wind"]))
	# turn: the stunt plane changes height soonest
	gt(float(s["dodge"]), float(d["dodge"]) * 1.5, "turn: the stunt plane jinks %d px in a quarter second, the dart %d px" % [int(s["dodge"]), int(d["dodge"])])
	gt(float(d["dodge"]), float(g["dodge"]) * 1.15, "turn: and the glider is the slowest to answer (%d px)" % int(g["dodge"]))
	# size: the dart is the slimmest
	lt(float(d["height"]), float(s["height"]), "the dart is slimmer than the stunt plane")
	lt(float(s["height"]), float(g["height"]), "which is slimmer than the glider")
	# each fold is the best at exactly one of speed / lift / turn, and none is better at everything than another
	var axes := ["speed", "glide", "dodge"]
	var best := {}
	for axis in axes:
		var top := ""
		for form in _forms():
			if top.is_empty() or float(m[form][axis]) > float(m[top][axis]):
				top = form
		best[axis] = top
	eq(str(best["speed"]), "dart", "the dart is the speed fold")
	eq(str(best["glide"]), "glider", "the glider is the lift fold")
	eq(str(best["dodge"]), "stunt", "the stunt plane is the turn fold")
	for one in _forms():
		for other in _forms():
			if one == other:
				continue
			var wins := 0
			for axis in axes:
				if float(m[one][axis]) > float(m[other][axis]):
					wins += 1
			gt(float(wins), 0.0, "%s beats %s at something" % [one, other])
			lt(float(wins), 3.0, "%s does not beat %s at everything" % [one, other])


func test_t01_the_trade_offs_show_up_on_the_course() -> void:
	var t := FlightFixtures.tuning()
	# a headwind: the dart cuts through, the glider stalls and crawls
	var crossing := {}
	for form in _forms():
		var s := FlightFixtures.sim_in(FlightFixtures.course([{"len": 2000, "winds": [{"kind": "headwind", "x0": 200, "x1": 720, "force": 80}]}]), form)
		var ticks := 0
		var stalled := false
		while s.x < 720.0 and ticks < 3000 and not s.dead:
			s.set_hold(s.alt + s.va * 0.1 < 350.0)
			s.step()
			if s.x > 200.0:
				ticks += 1
				stalled = stalled or s.stalled
		no(s.dead, "%s gets through the headwind alive when its pilot holds on" % form)
		crossing[form] = ticks
		eq(stalled, form == "glider", "%s %s in a headwind" % [form, "stalls" if form == "glider" else "keeps flying speed"])
	lt(float(int(crossing["dart"])) * 3.0, float(int(crossing["glider"])), "the dart crosses the headwind in %d ticks, the stalled glider needs %d" % [int(crossing["dart"]), int(crossing["glider"])])
	lt(float(int(crossing["dart"])), float(int(crossing["stunt"])), "and the dart is quicker than the stunt plane (%d ticks)" % int(crossing["stunt"]))
	# a slot: the dart has the most room
	var slot_gap := float(GameData.segments["pieces"]["slot"]["gates"][0]["gap"])
	var room := {}
	for form in _forms():
		room[form] = (slot_gap - float(t["forms"][form]["half_h"]) * 2.0) * 0.5
	gt(float(room["dart"]), float(room["glider"]) + 8.0, "in a %d px slot the dart has %d px to spare each side, the glider %d px" % [int(slot_gap), int(float(room["dart"])), int(float(room["glider"]))])
	gt(float(room["glider"]), 0.0, "though even the glider could squeeze through")
	# a slalom: the stunt plane changes line soonest
	var change := {}
	for form in _forms():
		var s2 := FlightFixtures.sim_in(FlightFixtures.course(), form)
		s2.set_hold(true)
		change[form] = FlightFixtures.step_until(s2, func() -> bool: return s2.alt >= 350.0 + 180.0, 600)
	lt(float(int(change["stunt"])), float(int(change["glider"])), "a 180 px line change takes the stunt plane %d ticks, the glider %d" % [int(change["stunt"]), int(change["glider"])])
	lt(float(int(change["glider"])), float(int(change["dart"])), "and the dart %d" % int(change["dart"]))


func test_t02_rapid_folding_has_a_brief_cooldown() -> void:
	var t := FlightFixtures.tuning()
	var cooldown := float(t["fold_cooldown"])
	ge(cooldown, 0.2, "the cooldown is long enough to stop the fold button being a blur")
	le(cooldown, 0.5, "and brief enough not to get in the way (%.2f s)" % cooldown)
	le(float(t["fold_time"]), cooldown, "the paper has always finished folding before it can fold again")
	var cooldown_ticks := int(round(cooldown * 60.0))
	var s := FlightFixtures.sim_in(FlightFixtures.course())
	ok(s.fold(), "the first fold happens at once")
	eq(s.form_id(), "dart", "glider folds to dart")
	# hammering the button on every tick: refused until the cooldown has run out
	var refused := 0
	for i in cooldown_ticks - 1:
		FlightFixtures.hold_level(s, 350.0, 1)
		if not s.fold():
			refused += 1
	eq(refused, cooldown_ticks - 1, "every press during the cooldown is refused")
	eq(s.form_id(), "dart", "the fold did not change")
	eq(s.folds, 1, "one fold counted")
	eq(FlightFixtures.count_events(s, "fold_denied"), cooldown_ticks - 1, "each refused press is reported, so the HUD can show it")
	FlightFixtures.hold_level(s, 350.0, 2)
	ok(s.fold(), "once the cooldown is over the next fold works")
	eq(s.form_id(), "stunt", "dart folds to stunt")
	FlightFixtures.hold_level(s, 350.0, cooldown_ticks + 1)
	ok(s.fold(), "and again")
	eq(s.form_id(), "glider", "stunt folds back to glider: three folds, in a fixed order")
	# a refused press does not push the cooldown back
	var q := FlightFixtures.sim_in(FlightFixtures.course())
	q.fold()
	FlightFixtures.hold_level(q, 350.0, cooldown_ticks / 2)
	var left := q.fold_cooldown
	no(q.fold(), "refused half-way through")
	eq(q.fold_cooldown, left, "the refused press left the cooldown where it was")
	# two seconds of button mashing gives a handful of folds, evenly spaced
	var mash := FlightFixtures.sim_in(FlightFixtures.course())
	var fold_ticks: Array[int] = []
	for i in 120:
		if mash.fold():
			fold_ticks.append(i)
		FlightFixtures.hold_level(mash, 350.0, 1)
	ge(fold_ticks.size(), 4, "mashing for 2 s still folds (%d times)" % fold_ticks.size())
	le(fold_ticks.size(), int(ceil(2.0 / cooldown)) + 1, "but no faster than the cooldown allows")
	for k in range(1, fold_ticks.size()):
		ge(fold_ticks[k] - fold_ticks[k - 1], cooldown_ticks, "folds %d and %d are at least a cooldown apart" % [k, k + 1])
	no(mash.dead, "and mashing the fold button never hurts the plane in open air")


func test_the_fold_morphs_the_hitbox_so_nothing_invisible_can_hit() -> void:
	var t := FlightFixtures.tuning()
	var s := FlightFixtures.sim_in(FlightFixtures.course(), "glider")
	var big := float(t["forms"]["glider"]["half_h"])
	var small := float(t["forms"]["dart"]["half_h"])
	eq(s.half_size().y, big, "a settled glider has the glider's size")
	s.fold()
	var last := s.half_size().y
	eq(last, big, "at the moment of the fold nothing has changed yet")
	var fold_ticks := int(ceil(float(t["fold_time"]) * 60.0))
	for i in fold_ticks + 1:
		FlightFixtures.hold_level(s, 350.0, 1)
		var h := s.half_size().y
		le(h, last + 0.001, "the hitbox shrinks steadily while folding to the dart")
		ge(h, small - 0.001, "and never gets smaller than the dart")
		last = h
	eq(s.half_size().y, small, "after %d ticks the fold is complete" % (fold_ticks + 1))
	eq(s.fold_progress, 1.0, "fold finished")
	# folding into a bigger shape inside a gap that is too tight is a real collision, but only once the paper has actually grown into the edge
	var tight := FlightFixtures.course([{"len": 3000, "centre": 350.0, "gates": [{"x": 100, "w": 2600, "gap": 30}]}])
	var d := FlightFixtures.sim_in(tight, "dart")
	d.launch_left = 99.0  # hands off, dead level
	FlightFixtures.step(d, 60)
	no(d.dead, "a dart flies level through a 30 px tunnel")
	ok(d.fold(), "fold to the stunt plane (20 px tall): it still fits")
	FlightFixtures.step(d, 30)
	no(d.dead, "the stunt plane fits the tunnel")
	ok(d.fold(), "fold to the glider (34 px tall): it cannot fit")
	var grown := 0.0
	for i in 30:
		if d.dead:
			break
		grown = d.half_size().y
		d.step()
	ok(d.dead, "the glider unfolding in a 30 px tunnel hits it")
	ge(grown, 14.0, "the hit came only when the wings had really reached the edge (half height %.1f px of 15)" % grown)
	ok(d.death_reason in ["stack", "hanger"], "and is reported as the obstacle it touched (%s)" % d.death_reason)


func test_t03_hold_climbs_and_release_sinks_in_every_form() -> void:
	var t := FlightFixtures.tuning()
	for form in _forms():
		var s := FlightFixtures.sim_in(FlightFixtures.course(), form)
		# feedback starts on the very next tick
		s.set_hold(true)
		s.step()
		gt(s.va, 0.0, "%s: one tick after the press it is already turning upwards" % form)
		FlightFixtures.step(s, 29)
		gt(s.alt, 350.0 + 20.0, "%s: half a second of holding climbs (%d px)" % [form, int(s.alt - 350.0)])
		near(s.va, float(t["forms"][form]["climb"]), 60.0 if form == "glider" else 1.0, "%s: at (or nearing) its climb rate" % form)
		s.set_hold(false)
		s.step()
		lt(s.va, float(t["forms"][form]["climb"]), "%s: one tick after letting go the climb is easing" % form)
		# it stops rising within its turn lag (the floaty glider takes longest), then comes down
		var lag_ticks := int(ceil(float(t["forms"][form]["climb"]) / float(t["forms"][form]["turn"]) * 60.0)) + 1
		var rising := FlightFixtures.step_until(s, func() -> bool: return s.va <= 0.0, 120)
		ok(rising >= 0 and rising <= lag_ticks, "%s: it stops rising %d ticks after letting go (its turn lag is %d)" % [form, rising, lag_ticks])
		le(lag_ticks, 30, "%s: never more than half a second" % form)
		var top := s.alt
		FlightFixtures.step(s, 60)
		lt(s.alt, top - 30.0, "%s: a second later it has come down %d px" % [form, int(top - s.alt)])
		near(s.va, -float(t["forms"][form]["sink"]), 1.0, "%s: sinking at its sink rate" % form)
		# within 100 ms of a press the sink has visibly eased
		var before := s.va
		s.set_hold(true)
		FlightFixtures.step(s, 6)
		gt(s.va - before, 40.0, "%s: 100 ms after pressing, the vertical speed has changed by %d px/s" % [form, int(s.va - before)])
		no(s.dead, "%s: still flying" % form)


func test_t03_a_tapping_thumb_can_hold_a_line_and_change_lines() -> void:
	# a thumb that decides only 12 times a second
	for form in _forms():
		for fast in [false, true]:
			var s := FlightFixtures.sim_in(FlightFixtures.course(), form)
			if fast:
				FlightFixtures.at_top_speed(s)
			var label := "%s at %s speed" % [form, "top" if fast else "starting"]
			var target := 350.0
			var worst := 0.0
			for i in 360:
				if i % 5 == 0:
					s.set_hold(s.alt + s.va * 0.15 < target)
				s.step()
				if i >= 60:
					worst = maxf(worst, absf(s.alt - target))
			lt(worst, 25.0, "%s: holds a line within %d px for five seconds" % [label, int(worst)])
			# climb to a line 150 px higher
			target = 500.0
			var up_ticks := -1
			for i in 240:
				if i % 5 == 0:
					s.set_hold(s.alt + s.va * 0.15 < target)
				s.step()
				if up_ticks < 0 and absf(s.alt - target) < 25.0:
					up_ticks = i
			ok(up_ticks >= 0 and up_ticks <= 150, "%s: reaches a line 150 px higher in %d ticks" % [label, up_ticks])
			# and come back down 150 px
			target = 350.0
			var down_ticks := -1
			for i in 300:
				if i % 5 == 0:
					s.set_hold(s.alt + s.va * 0.15 < target)
				s.step()
				if down_ticks < 0 and absf(s.alt - target) < 25.0:
					down_ticks = i
			ok(down_ticks >= 0 and down_ticks <= 190, "%s: comes back down 150 px in %d ticks" % [label, down_ticks])
			no(s.dead, "%s: never in danger in open air" % label)


func test_the_throw_glides_level_until_the_first_press() -> void:
	var t := FlightFixtures.tuning()
	var glide_ticks := int(float(t["launch_glide"]) * 60.0)
	var s := FlightSim.new(t, FlightFixtures.course(), 0)
	eq(s.form_id(), "glider", "a flight starts as the glider")
	eq(s.alt, float(t["start_alt"]), "at the starting height")
	FlightFixtures.step(s, glide_ticks - 2)
	eq(s.alt, float(t["start_alt"]), "hands off: the throw carries it level for %.1f s" % float(t["launch_glide"]))
	FlightFixtures.step(s, 30)
	lt(s.alt, float(t["start_alt"]), "after that it starts to sink")
	# pressing takes over at once
	var p := FlightSim.new(t, FlightFixtures.course(), 0)
	FlightFixtures.step(p, 10)
	p.set_hold(true)
	eq(p.launch_left, 0.0, "the first press ends the launch glide")
	FlightFixtures.step(p, 10)
	gt(p.alt, float(t["start_alt"]), "and the plane climbs")
	p.set_hold(false)
	FlightFixtures.step(p, 40)
	lt(p.va, 0.0, "letting go now sinks: the glide does not come back")


func test_the_ceiling_stops_the_climb_but_is_not_a_crash() -> void:
	var t := FlightFixtures.tuning()
	for form in _forms():
		var s := FlightFixtures.sim_in(FlightFixtures.course(), form)
		s.set_hold(true)
		FlightFixtures.step(s, 300)
		no(s.dead, "%s: pinned against the ceiling it is still flying" % form)
		le(s.alt + s.half_size().y, float(t["world_height"]), "%s: and still inside the corridor" % form)
		near(s.alt, float(t["world_height"]) - s.half_size().y - float(t["ceiling_margin"]), 0.01, "%s: resting just under the ceiling" % form)
		s.set_hold(false)
		FlightFixtures.step(s, 30)
		lt(s.alt, float(t["world_height"]) - 40.0, "%s: letting go drops away from it at once" % form)


func test_a_crash_ends_the_flight_exactly_once() -> void:
	var t := FlightFixtures.tuning()
	# the floor
	var s := FlightFixtures.sim_in(FlightFixtures.course(), "stunt")
	ge(FlightFixtures.step_until(s, func() -> bool: return s.dead, 600), 0, "hands off, the plane comes down")
	eq(s.death_reason, "ground", "it hit the floor")
	eq(s.death_form, "stunt", "as the stunt plane")
	eq(s.game_overs, 1, "one game over")
	eq(FlightFixtures.count_events(s, "die"), 1, "one die event")
	var frozen := [s.x, s.alt, s.tick, s.score, s.events.size()]
	FlightFixtures.step(s, 120)
	s.fold()
	s.set_hold(true)
	FlightFixtures.step(s, 10)
	eq([s.x, s.alt, s.tick, s.score, s.events.size()], frozen, "nothing moves, scores or folds after the crash")
	eq(s.game_overs, 1, "and it cannot crash twice")
	# each kind of obstacle is named
	var cases := {
		"stack": {"len": 900, "centre": 350.0, "stacks": [{"x": 300, "w": 60, "top": 100}]},
		"hanger": {"len": 900, "centre": 350.0, "hangers": [{"x": 300, "w": 60, "bottom": -100}]},
		"floater": {"len": 900, "centre": 350.0, "floaters": [{"x": 300, "dy": 0, "r": 24}]},
	}
	for kind in cases:
		var c := FlightFixtures.sim_in(FlightFixtures.course([cases[kind]]), "glider")
		c.launch_left = 99.0
		ge(FlightFixtures.step_until(c, func() -> bool: return c.dead, 600), 0, "flying level into a %s ends the flight" % kind)
		eq(c.death_reason, str(kind), "and the result names the %s" % kind)
		lt(c.x, 300.0 + 30.0, "at its near side, not somewhere inside it")
	near(float(t["world_height"]), 700.0, 0.1, "corridor height the cases above assume")


func test_assist_forgives_one_soft_bump_but_not_a_head_on_hit() -> void:
	var t := FlightFixtures.tuning()
	# touching the floor with the assist bounce in hand
	var s := FlightFixtures.sim_in(FlightFixtures.course(), "glider")
	s.bounces_left = 1
	ge(FlightFixtures.step_until(s, func() -> bool: return s.bounces_used > 0, 600), 0, "hands off, it reaches the floor")
	no(s.dead, "the first touch of the floor is forgiven")
	eq(s.bounces_left, 0, "that used the one warning bounce")
	gt(s.va, 0.0, "it bounces upwards")
	gt(s.invulnerable, 0.0, "and gets a moment to recover")
	var bounce := FlightFixtures.last_event(s, "bounce")
	eq(str(bounce["kind"]), "ground", "the bounce is reported with what was touched")
	eq(int(bounce["left"]), 0, "and how many are left")
	ge(FlightFixtures.step_until(s, func() -> bool: return s.dead, 900), 0, "hands off again, the second touch")
	eq(s.death_reason, "ground", "ends the flight")
	# clipping the top edge of a stack is soft; flying straight into its face is not
	var stack := {"len": 900, "centre": 350.0, "stacks": [{"x": 300, "w": 60, "top": 0}]}
	var clip := FlightFixtures.sim_in(FlightFixtures.course([stack]), "glider")
	clip.bounces_left = 1
	clip.alt = 350.0 + 8.0  # the middle of the plane is above the top edge, its belly is not
	clip.launch_left = 99.0
	FlightFixtures.step_until(clip, func() -> bool: return clip.bounces_used > 0 or clip.dead, 600)
	no(clip.dead, "clipping the edge of a stack is forgiven once")
	eq(clip.bounces_used, 1, "with the warning bounce")
	gt(clip.va, 0.0, "which pushes the plane away from the stack")
	FlightFixtures.hold_level(clip, 450.0, 120)
	no(clip.dead, "and it flies on")
	var head_on := FlightFixtures.sim_in(FlightFixtures.course([stack]), "glider")
	head_on.bounces_left = 1
	head_on.alt = 350.0 - 60.0
	head_on.launch_left = 99.0
	FlightFixtures.step_until(head_on, func() -> bool: return head_on.dead or head_on.x > 500.0, 600)
	ok(head_on.dead, "flying straight into the face of a stack is a crash even with the assist")
	eq(head_on.bounces_left, 1, "the bounce was not spent on it")
	no(bool(FlightFixtures.last_event(head_on, "die")["soft"]), "and the crash is recorded as a hard hit")
	# bumping a floater is soft
	var lantern := FlightFixtures.sim_in(FlightFixtures.course([{"len": 900, "centre": 350.0, "floaters": [{"x": 300, "dy": -10, "r": 24}]}]), "glider")
	lantern.bounces_left = 1
	lantern.launch_left = 99.0
	FlightFixtures.step_until(lantern, func() -> bool: return lantern.bounces_used > 0 or lantern.dead, 600)
	no(lantern.dead, "bumping a floater is forgiven once")
	gt(lantern.va, 0.0, "and the plane bounces away from it (upwards: it hit the top half)")
	# without the assist nothing is forgiven
	var plain := FlightFixtures.sim_in(FlightFixtures.course([stack]), "glider")
	plain.alt = 358.0
	plain.launch_left = 99.0
	FlightFixtures.step_until(plain, func() -> bool: return plain.dead or plain.x > 500.0, 600)
	ok(plain.dead, "assist off: the same clip ends the flight")
	eq(int(t["assist_bounces"]), 1, "the assist is one bounce per flight")


func test_practice_forgives_every_bump_and_ghosts_end_in_clear_air() -> void:
	var t := FlightFixtures.tuning()
	# the first flight: even head-on hits bounce, as often as it takes
	var wall := {"len": 700, "centre": 350.0, "stacks": [{"x": 300, "w": 60, "top": 200}]}
	var s := FlightFixtures.sim_in(FlightFixtures.course([wall, wall, wall]), "glider")
	s.practice = true
	s.bounces_left = 1
	for i in 2400:
		s.set_hold(s.alt + s.va * 0.1 < 300.0)  # keeps flying into the walls
		s.step()
	no(s.dead, "three walls later the practice flight is still going")
	ge(s.bounces_used, 3, "each wall was a bounce (%d)" % s.bounces_used)
	eq(s.bounces_left, 1, "and none of them used up the assist bounce")
	ok(bool(FlightFixtures.last_event(s, "bounce")["free"]), "practice bounces are reported as free")
	# a ghost stays a ghost until it is clear of what it bumped into
	var long_stack := {"len": 1500, "centre": 350.0, "stacks": [{"x": 200, "w": 700, "top": 0}]}
	var g := FlightFixtures.sim_in(FlightFixtures.course([long_stack]), "glider")
	g.bounces_left = 1
	g.alt = 358.0
	g.launch_left = 99.0
	FlightFixtures.step_until(g, func() -> bool: return g.bounces_used > 0, 600)
	# dive back into the stack and stay inside it for longer than the recovery time
	var inside_ticks := 0
	for i in 400:
		g.set_hold(g.alt < 300.0)
		g.step()
		if g.x > 220.0 and g.x < 880.0 and g.alt < 340.0:
			inside_ticks += 1
			gt(g.invulnerable, 0.0, "inside the stack it is still a ghost")
	gt(float(inside_ticks) / 60.0, float(t["bounce_invulnerable"]), "it stayed inside for %.1f s, longer than the %.1f s recovery" % [float(inside_ticks) / 60.0, float(t["bounce_invulnerable"])])
	no(g.dead, "and was never destroyed for it")
	FlightFixtures.hold_level(g, 350.0, 240)
	no(g.dead, "it comes out the far side alive")
	eq(g.invulnerable, 0.0, "and solid again")
	# lying on the floor is no way to stay a ghost
	var f := FlightFixtures.sim_in(FlightFixtures.course(), "glider")
	f.bounces_left = 1
	var floor_ticks := FlightFixtures.step_until(f, func() -> bool: return f.dead, 1200)
	ok(f.dead, "a plane left on the floor is down once its recovery time is over")
	eq(f.bounces_used, 1, "after its one bounce")
	lt(float(floor_ticks), 60.0 * 12.0, "within a few seconds, not never")


func test_stamps_are_collected_once_and_add_to_the_score() -> void:
	var t := FlightFixtures.tuning()
	var c := FlightFixtures.course([{"len": 2000, "centre": 350.0, "stamps": [[300, 0], [500, 0], [700, 200]]}])
	var s := FlightFixtures.sim_in(c, "glider")
	s.launch_left = 99.0
	FlightFixtures.step_until(s, func() -> bool: return s.x > 900.0, 1200)
	eq(s.stamps, 2, "the two stamps on the flight line are collected, the one far above is not")
	eq(FlightFixtures.count_events(s, "stamp"), 2, "one event each")
	ok(s.is_stamp_taken("0:s0") and s.is_stamp_taken("0:s1") and not s.is_stamp_taken("0:s2"), "the course knows which are gone")
	eq(s.score, s.meters * int(t["score"]["per_meter"]) + 2 * int(t["score"]["stamp"]), "score = distance + stamps")
	eq(s.meters, int(s.x / float(t["px_per_meter"])), "distance is counted in metres")
	# a stamp is taken when the plane touches it, not from far away
	var far := FlightFixtures.sim_in(FlightFixtures.course([{"len": 2000, "centre": 350.0, "stamps": [[300, 60]]}]), "dart")
	far.launch_left = 99.0
	FlightFixtures.step_until(far, func() -> bool: return far.x > 500.0, 600)
	eq(far.stamps, 0, "60 px away is a miss")


func _level_sim(pieces: Array, form: String, alt: float) -> FlightSim:
	var s := FlightFixtures.sim_in(FlightFixtures.course(pieces), form)
	s.alt = alt
	s.launch_left = 999.0  # hands off, dead level
	return s


func test_tricks_close_shave_thread_skim_and_soar() -> void:
	var t := FlightFixtures.tuning()
	var half := float(t["forms"]["glider"]["half_h"])
	var stack := {"len": 900, "centre": 350.0, "stacks": [{"x": 300, "w": 60, "top": 0}]}
	# close shave
	var shave := _level_sim([stack], "glider", 350.0 + half + 8.0)
	FlightFixtures.step_until(shave, func() -> bool: return shave.x > 500.0, 600)
	eq(shave.tricks, 1, "clearing a stack by 8 px is a close shave")
	var e := FlightFixtures.last_event(shave, "trick")
	eq(str(e["kind"]), "close_shave", "named as such")
	eq(int(e["points"]), int(t["score"]["close_shave"]), "worth its points")
	eq(shave.trick_points, int(t["score"]["close_shave"]), "added to the score")
	var wide := _level_sim([stack], "glider", 350.0 + half + float(t["close_shave_px"]) + 6.0)
	FlightFixtures.step_until(wide, func() -> bool: return wide.x > 500.0, 600)
	eq(wide.tricks, 0, "clearing it with room to spare is not a trick")
	# thread the needle
	var slot := _level_sim([FlightFixtures.gate(300.0, float(t["thread_gap_px"]) - 2.0)], "dart", 350.0)
	FlightFixtures.step_until(slot, func() -> bool: return slot.x > 500.0, 600)
	eq(FlightFixtures.count_events(slot, "trick"), 1, "flying a dart through a %d px slot is one trick" % int(float(t["thread_gap_px"]) - 2.0))
	eq(str(FlightFixtures.last_event(slot, "trick")["kind"]), "thread", "threading the needle")
	var gate := _level_sim([FlightFixtures.gate(300.0, 200.0)], "dart", 350.0)
	FlightFixtures.step_until(gate, func() -> bool: return gate.x > 500.0, 600)
	eq(gate.tricks, 0, "an ordinary gate is not a trick")
	# floor skim: once per pass, re-armed by climbing away
	var low := _level_sim([], "dart", float(t["forms"]["dart"]["half_h"]) + float(t["skim_px"]) - 10.0)
	FlightFixtures.step(low, int(float(t["skim_seconds"]) * 60.0) - 3)
	eq(low.tricks, 0, "not yet a skim")
	FlightFixtures.step(low, 6)
	eq(low.tricks, 1, "%.1f s just above the floor is a skim" % float(t["skim_seconds"]))
	FlightFixtures.step(low, 200)
	eq(low.tricks, 1, "staying down there does not pay again")
	low.alt = 300.0
	low.step()
	low.alt = float(t["forms"]["dart"]["half_h"]) + 10.0
	FlightFixtures.step(low, int(float(t["skim_seconds"]) * 60.0) + 3)
	eq(low.tricks, 2, "climbing away and coming back does")
	# soar: the glider in rising air, once per updraft
	var air := {"len": 3000, "centre": 350.0, "winds": [{"kind": "updraft", "x0": 100, "x1": 2500, "force": 170}]}
	var soar := FlightFixtures.sim_in(FlightFixtures.course([air]), "glider")
	FlightFixtures.step_until(soar, func() -> bool: return soar.tricks > 0, 600)
	eq(str(FlightFixtures.last_event(soar, "trick")["kind"]), "soar", "a glider riding rising air soars")
	FlightFixtures.step(soar, 300)
	eq(soar.tricks, 1, "once per updraft")
	var no_soar := FlightFixtures.sim_in(FlightFixtures.course([air]), "dart")
	FlightFixtures.hold_level(no_soar, 350.0, 600)
	eq(no_soar.tricks, 0, "a dart in the same air does not")


func test_trick_combos_multiply_expire_and_cap() -> void:
	var t := FlightFixtures.tuning()
	var half := float(t["forms"]["dart"]["half_h"])
	var pts := int(t["score"]["close_shave"])
	# stacks 200 px apart: a dart passes one every second or so, inside the combo window
	var stacks: Array = []
	for k in 8:
		stacks.append({"x": 300 + k * 200, "w": 40, "top": 0})
	var s := _level_sim([{"len": 4000, "centre": 350.0, "stacks": stacks}], "dart", 350.0 + half + 6.0)
	FlightFixtures.step_until(s, func() -> bool: return s.tricks >= 2, 1200)
	var second := FlightFixtures.last_event(s, "trick")
	eq(int(second["combo"]), 2, "a second trick inside the window is a x2 combo")
	eq(int(second["points"]), pts * 2, "worth double")
	eq(s.multiplier(), 2, "the HUD multiplier follows")
	FlightFixtures.step_until(s, func() -> bool: return s.tricks >= 8, 3000)
	eq(s.best_combo, int(t["combo_cap"]), "the combo stops growing at x%d" % int(t["combo_cap"]))
	eq(int(FlightFixtures.last_event(s, "trick")["points"]), pts * int(t["combo_cap"]), "and so do the points per trick")
	var total := 0
	for k in 8:
		total += pts * mini(k + 1, int(t["combo_cap"]))
	eq(s.trick_points, total, "the eight tricks add up exactly")
	# the combo runs out
	FlightFixtures.step(s, int(float(t["combo_window"]) * 60.0) + 2)
	eq(s.combo, 0, "after %.1f s without a trick the combo is over" % float(t["combo_window"]))
	eq(s.multiplier(), 1, "back to x1")
	eq(s.best_combo, int(t["combo_cap"]), "the best combo of the flight is remembered")
	# a bump breaks a combo
	var b := _level_sim([{"len": 4000, "centre": 350.0, "stacks": stacks}], "dart", 350.0 + half + 6.0)
	b.bounces_left = 1
	FlightFixtures.step_until(b, func() -> bool: return b.tricks >= 2, 1200)
	b.alt = 350.0 + 2.0  # clip the next stack
	FlightFixtures.step_until(b, func() -> bool: return b.bounces_used > 0, 600)
	eq(b.combo, 0, "a bump ends the combo")


func test_wind_pushes_each_form_by_its_wind_factor() -> void:
	var t := FlightFixtures.tuning()
	for form in _forms():
		var f: Dictionary = t["forms"][form]
		# headwind
		var s := FlightFixtures.sim_in(FlightFixtures.course([{"len": 3000, "winds": [{"kind": "headwind", "x0": 200, "x1": 1200, "force": 80}]}]), form)
		FlightFixtures.hold_level(s, 350.0, 5)
		var still := s.forward
		near(still, s.base_speed() * float(f["speed"]), 0.05, "%s: in still air it flies at base speed x %.2f" % [form, float(f["speed"])])
		eq(s.wind_kind, "", "%s: no wind yet" % form)
		while s.x < 260.0:
			FlightFixtures.hold_level(s, 350.0, 1)
		eq(s.wind_kind, "headwind", "%s: the sim knows it is in a headwind" % form)
		eq(FlightFixtures.count_events(s, "wind"), 1, "%s: entering it is announced once" % form)
		var want := maxf(float(t["min_forward_speed"]), s.base_speed() * float(f["speed"]) - 80.0 * float(f["wind"]))
		near(s.forward, want, 0.05, "%s: the headwind takes 80 x %.2f off its speed (%d -> %d px/s)" % [form, float(f["wind"]), int(still), int(s.forward)])
		eq(s.stalled, want < float(t["stall_speed"]), "%s: stalled only if that leaves it below flying speed" % form)
		while s.x < 1260.0 and not s.dead:
			FlightFixtures.hold_level(s, 350.0, 1)
		eq(s.wind_kind, "", "%s: and knows when it is out again" % form)
		no(s.stalled, "%s: flying speed is back" % form)
		no(s.dead, "%s: alive" % form)
		# updraft
		var calm := FlightFixtures.sim_in(FlightFixtures.course(), form)
		var lift := FlightFixtures.sim_in(FlightFixtures.course([{"len": 3000, "winds": [{"kind": "updraft", "x0": 0, "x1": 3000, "force": 170}]}]), form)
		FlightFixtures.step(calm, 30)
		FlightFixtures.step(lift, 30)
		near(lift.alt - calm.alt, 170.0 * float(f["wind"]) * 0.5, 2.0, "%s: half a second of rising air lifts it 170 x %.2f x 0.5 px" % [form, float(f["wind"])])
	# the stall: holding on still climbs, but only weakly; letting go drops fast; one fold ends it
	var g := FlightFixtures.sim_in(FlightFixtures.course([{"len": 3000, "winds": [{"kind": "headwind", "x0": 0, "x1": 2500, "force": 80}]}]), "glider")
	g.alt = 150.0
	g.set_hold(true)
	FlightFixtures.step_until(g, func() -> bool: return g.stalled, 300)
	eq(FlightFixtures.count_events(g, "stall"), 1, "the stall is announced once")
	FlightFixtures.step(g, 60)
	var level := g.alt
	FlightFixtures.step(g, 60)
	var stalled_climb := g.alt - level
	near(stalled_climb, float(t["forms"]["glider"]["climb"]) - float(t["stall_sink"]), 2.0, "a stalled glider whose pilot holds on climbs only %d px/s instead of %d" % [int(stalled_climb), int(float(t["forms"]["glider"]["climb"]))])
	gt(stalled_climb, 30.0, "but it does still answer the controls")
	g.set_hold(false)
	var top := g.alt
	FlightFixtures.step(g, 40)
	lt(g.alt, top - 60.0, "letting go in a stall drops fast (%d px in 40 ticks)" % int(top - g.alt))
	g.set_hold(true)
	ok(g.fold(), "one tap on FOLD")
	g.step()
	no(g.stalled, "and the dart is flying again on the next tick")
	eq(FlightFixtures.count_events(g, "recover"), 1, "the recovery is announced")
	FlightFixtures.step(g, 60)
	gt(g.va, 0.0, "it climbs away")
	no(g.dead, "alive")


func test_t04_wind_cannot_force_a_crash_in_any_form() -> void:
	var t := FlightFixtures.tuning()
	var flights := 0
	var gate_limits := CourseGen.centre_limits(t, GameData.segments["pieces"]["gate"])
	for wind_id in ["headwind", "updraft"]:
		var raw: Dictionary = GameData.segments["pieces"][wind_id]
		ok((raw["winds"] as Array).size() > 0, "%s is a wind piece" % wind_id)
		var limits := CourseGen.centre_limits(t, raw)
		for centre in [limits.x, (limits.x + limits.y) * 0.5, limits.y]:
			for shift in [-float(t["max_line_shift"]), 0.0, float(t["max_line_shift"])]:
				for form in _forms():
					for fast in [false, true]:
						# open air, the wind piece, then a gate as far up or down as the generator may ever put it
						var wind_piece := FlightFixtures.piece(wind_id, float(centre))
						var exit_line := float(centre) + float(raw.get("exit", 0.0))
						var gate := FlightFixtures.piece("gate", clampf(exit_line + float(shift), gate_limits.x, gate_limits.y))
						var c := FlightFixtures.course([{"len": 640, "centre": float(centre)}, wind_piece, gate])
						var s := FlightFixtures.sim_in(c, form)
						s.alt = float(centre) + float(raw.get("entry", 0.0))
						if fast:
							FlightFixtures.at_top_speed(s)
						var bot := FlightAutopilot.new(s)
						bot.fixed_form = form  # never folds: whatever shape it is in must be able to cope
						FlightFixtures.fly(bot, func() -> bool: return s.x > float(c.segment(2)["x1"]), 9000)
						no(s.dead, "%s as the %s (%s speed), piece at %d, next gate %+d: %s" % [wind_id, form, "top" if fast else "starting", int(centre), int(shift),
							"flew through" if not s.dead else "CRASHED into %s at x %d alt %d" % [s.death_reason, int(s.x), int(s.alt)]])
						eq(s.bounces_used, 0, "without touching anything")
						flights += 1
	eq(flights, 2 * 3 * 3 * 3 * 2, "every wind piece x 3 heights x 3 following gates x 3 folds x 2 speeds was flown")
	# and the fold each wind piece asks for never stalls in it
	for id in GameData.segments["pieces"]:
		var p: Dictionary = GameData.segments["pieces"][id]
		for w in p.get("winds", []):
			if str(w["kind"]) == "headwind":
				var f: Dictionary = t["forms"][str(p["form"])]
				gt(float(t["base_speed_start"]) * float(f["speed"]) - float(w["force"]) * float(f["wind"]), float(t["stall_speed"]),
					"%s: the %s it suggests keeps flying speed even at the slowest point of a flight" % [id, p["form"]])


func test_t05_restart_clears_fold_state() -> void:
	var t := FlightFixtures.tuning()
	var c := FlightFixtures.course()
	var s := FlightSim.new(t, c, 0)
	s.set_hold(true)
	s.fold()
	FlightFixtures.step(s, int(float(t["fold_cooldown"]) * 60.0) + 1)
	s.fold()
	FlightFixtures.step(s, 3)
	eq(s.form_id(), "stunt", "two folds in: flying as the stunt plane")
	lt(s.fold_progress, 1.0, "caught in the middle of a fold")
	gt(s.fold_cooldown, 0.0, "with the cooldown running")
	eq(s.folds, 2, "two folds counted")
	# a new flight on a fresh simulation (what Retry and "New flight" do)
	var again := FlightSim.new(t, FlightFixtures.course(), 0)
	eq(again.form_id(), "glider", "the new flight starts as the glider")
	eq(again.fold_cooldown, 0.0, "with no cooldown left over")
	eq(again.fold_progress, 1.0, "not in the middle of a fold")
	eq(again.folds, 0, "and no folds counted")
	eq(again.half_size(), Vector2(float(t["forms"]["glider"]["half_w"]), float(t["forms"]["glider"]["half_h"])), "with the glider's hitbox")
	ok(again.fold(), "its first fold is not held back by the old cooldown")
	# putting the same simulation back at a segment start (what a resume does) clears it too
	s.place_in(0)
	eq(s.form_id(), "glider", "re-placed: glider")
	eq(s.fold_cooldown, 0.0, "re-placed: no cooldown")
	eq(s.fold_progress, 1.0, "re-placed: fold settled")
	eq(s.prev_form_i, 0, "re-placed: nothing to morph from")
	no(s.holding, "re-placed: no stuck input")
	eq(s.launch_left, float(t["launch_glide"]), "re-placed: a fresh launch glide")
	# through the session layer, after a crash
	var d: Dictionary = Progress.DEFAULTS.duplicate(true)
	var first := RunSession.start_new(d)
	first.sim.set_hold(true)
	first.sim.fold()
	FlightFixtures.step(first.sim, 30)
	first.sim.fold()
	first.sim.set_hold(false)
	FlightFixtures.step_until(first.sim, func() -> bool: return first.sim.dead, 1200)
	ok(first.sim.dead, "the first flight crashes as the %s" % first.sim.form_id())
	first.finish(d)
	var retry := RunSession.start_new(d)
	eq(retry.sim.form_id(), "glider", "Retry: back to the glider")
	eq(retry.sim.fold_cooldown, 0.0, "Retry: no cooldown")
	eq(retry.sim.folds, 0, "Retry: fold count starts again")
	no(retry.sim.dead, "Retry: alive")
	eq(retry.sim.x, 0.0, "Retry: back at the start")


func test_same_seed_and_inputs_give_identical_flights() -> void:
	var t := FlightFixtures.tuning()
	var sims: Array[FlightSim] = []
	for k in 2:
		var s := FlightSim.new(t, GameData.make_course(7), 0)
		s.practice = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		for i in 3000:
			if rng.randf() < 0.08:
				s.set_hold(not s.holding)
			if rng.randf() < 0.01:
				s.fold()
			s.step()
		sims.append(s)
	eq(sims[0].x, sims[1].x, "same distance")
	eq(sims[0].alt, sims[1].alt, "same height")
	eq(sims[0].score, sims[1].score, "same score")
	eq(sims[0].stamps, sims[1].stamps, "same stamps")
	eq(sims[0].bounces_used, sims[1].bounces_used, "same bumps")
	eq(sims[0].form_id(), sims[1].form_id(), "same fold")
	gt(sims[0].x, 3000.0, "and the flight actually went somewhere (%d px)" % int(sims[0].x))


func test_frame_rate_independence_30_vs_60_fps() -> void:
	var t := FlightFixtures.tuning()
	var results: Array[FlightSim] = []
	for fps in [60, 30, 144]:
		var s := FlightSim.new(t, GameData.make_course(11), 0)
		var bot := FlightAutopilot.new(s)
		var clock := SimClock.new()
		var frames := int(12.0 * float(fps))
		for i in frames:
			for k in clock.advance(1.0 / float(fps)):
				bot.act()
				s.step()
		results.append(s)
	for k in [1, 2]:
		near(float(results[k].tick), float(results[0].tick), 1.0, "the same number of simulation ticks at every frame rate")
	# compare at an identical tick count
	var common: int = mini(results[0].tick, mini(results[1].tick, results[2].tick))
	var replay: Array[FlightSim] = []
	for k in 3:
		var s2 := FlightSim.new(t, GameData.make_course(11), 0)
		var bot2 := FlightAutopilot.new(s2)
		for i in common:
			bot2.act()
			s2.step()
		replay.append(s2)
	eq(replay[0].x, replay[1].x, "identical distance")
	eq(replay[0].alt, replay[2].alt, "identical height")
	no(results[0].dead or results[1].dead or results[2].dead, "and the flight is fine at 30, 60 and 144 fps")
	near(results[1].x, results[0].x, results[0].forward / 60.0 * 2.0 + 0.01, "30 fps covers the same ground as 60 fps")
	near(results[2].x, results[0].x, results[0].forward / 60.0 * 2.0 + 0.01, "and so does 144 fps")


func test_checkpoint_and_resume_restore_the_flight() -> void:
	var t := FlightFixtures.tuning()
	var s := FlightSim.new(t, GameData.make_course(5), 0)
	s.bounces_left = 1
	var bot := FlightAutopilot.new(s)
	bot.collect = true
	FlightFixtures.fly(bot, func() -> bool: return s.max_segment >= 6, 20000)
	no(s.dead, "the reference pilot reaches the 7th piece")
	var cp := s.checkpoint()
	eq(int(cp["segment"]), 6, "the checkpoint records the piece")
	gt(float(int(cp["stamps"])), 0.0, "and the stamps so far (%d)" % int(cp["stamps"]))
	var r := FlightSim.new(t, GameData.make_course(5), int(cp["segment"]))
	r.apply_checkpoint(cp)
	eq(r.stamps, s.stamps, "stamps restored")
	eq(r.meters, int(cp["meters"]), "distance restored")
	eq(r.trick_points, s.trick_points, "trick points restored")
	eq(r.folds, s.folds, "fold count restored")
	eq(r.bounces_left, 1, "the unused assist bounce is still there")
	eq(r.score, Progress.score_of(r.meters, r.trick_points, r.stamps), "and the score follows from them")
	eq(r.x, float(r.course.segment(6)["x0"]), "the plane is back at the start of that piece")
	eq(r.alt, float(r.course.segment(5)["exit"]), "on the line out of the piece before")
	eq(r.form_id(), "glider", "as a freshly thrown glider")
	eq(r.launch_left, float(t["launch_glide"]), "gliding level until the first press")
	near(r.base_speed(), s.base_speed(), 2.0, "at the speed the flight had reached")
	var bot2 := FlightAutopilot.new(r)
	FlightFixtures.fly(bot2, func() -> bool: return r.max_segment >= 12, 20000)
	no(r.dead, "and the flight carries on from there")
	gt(float(r.meters), float(int(cp["meters"])), "adding to the distance already flown")


func test_random_input_stress_keeps_every_invariant() -> void:
	var t := FlightFixtures.tuning()
	var height := float(t["world_height"])
	var rng := RandomNumberGenerator.new()
	var ticks := 0
	var deaths := 0
	var bumps := 0
	var deepest := 0
	var kinds := {}
	var winds := {}
	# how often the thumb does something random instead of flying properly
	var chaos_levels := [0.0015, 0.006, 0.02, 0.08]
	for seed_value in range(1, 13):
		rng.seed = 1000 + seed_value
		var chaos: float = chaos_levels[seed_value % chaos_levels.size()]
		var practice := seed_value % 3 == 0
		var s := FlightSim.new(t, GameData.make_course(seed_value, seed_value % 4 == 0), 0)
		s.practice = practice
		s.bounces_left = seed_value % 2
		var bot := FlightAutopilot.new(s)
		var last_score := 0
		var last_x := 0.0
		var random_left := 0
		for i in 9000:
			if random_left > 0:
				random_left -= 1
			elif rng.randf() < chaos:
				random_left = rng.randi_range(8, 70)
				s.set_hold(rng.randf() < 0.5)
			else:
				bot.decide()
				s.set_hold(bot.want_hold)
				if bot.want_fold:
					s.fold()
			if rng.randf() < chaos * 2.0:
				s.fold()
			s.step()
			ticks += 1
			if is_nan(s.alt) or is_nan(s.x) or is_nan(s.va):
				fail("NaN in the flight state (seed %d tick %d)" % [seed_value, i])
				return
			if s.alt < 0.0 or s.alt > height or s.x < last_x or s.score < last_score or s.fold_progress < 0.0 or s.fold_progress > 1.0 \
					or s.fold_cooldown > float(t["fold_cooldown"]) + 0.001 or s.combo > int(t["combo_cap"]) or s.events.size() > FlightSim.MAX_EVENTS \
					or s.invulnerable < 0.0 or s.forward < float(t["min_forward_speed"]) - 0.001 or s.bounces_left < 0 or s.course.window_size() > 6:
				fail("invariant broken (seed %d tick %d): alt %.1f x %.1f score %d fold %.2f cooldown %.2f combo %d events %d window %d" % [
					seed_value, i, s.alt, s.x, s.score, s.fold_progress, s.fold_cooldown, s.combo, s.events.size(), s.course.window_size()])
				return
			last_score = s.score
			last_x = s.x
			for e in s.events:
				if str(e["type"]) == "wind":
					winds[str(e["kind"])] = true
				elif str(e["type"]) == "bounce":
					kinds[str(e["kind"])] = true
					bumps += 1
			s.events.clear()
			deepest = maxi(deepest, s.max_segment)
			if s.dead:
				if practice:
					fail("a practice flight ended (seed %d tick %d, %s)" % [seed_value, i, s.death_reason])
					return
				deaths += 1
				kinds[s.death_reason] = true
				s = FlightSim.new(t, GameData.make_course(seed_value + deaths), 0)
				s.bounces_left = deaths % 2
				bot = FlightAutopilot.new(s)
				last_score = 0
				last_x = 0.0
				random_left = 0
	ok(true, "%d ticks of nervous flying: %d crashes, %d bumps, furthest piece %d, touched %s, winds %s" % [ticks, deaths, bumps, deepest, str(kinds.keys()), str(winds.keys())])
	gt(float(deaths), 10.0, "the stress run really did crash planes (%d)" % deaths)
	gt(float(bumps), 10.0, "and bounce them (%d)" % bumps)
	ge(deepest, 30, "and reached deep into the course (piece %d)" % deepest)
	for kind in ["ground", "stack", "hanger", "floater"]:
		ok(kinds.has(kind), "it met the %s" % kind)
	ok(winds.has("headwind") and winds.has("updraft"), "and both winds")
