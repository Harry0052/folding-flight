extends TestCase
## The generated course: fairness (blueprint T04 on real courses), launch content, seeds.

const SEGMENTS := 60


func _courses(seeds: Array, tutorial: bool = false) -> Array:
	var out: Array = []
	for seed_value in seeds:
		var c := GameData.make_course(int(seed_value), tutorial)
		c.segment(SEGMENTS)
		out.append(c)
	return out


func _all_seeds() -> Array:
	GameData.ensure_loaded()
	return range(1, int(GameData.tuning["seed_pool"]) + 1)


func test_same_seed_builds_the_same_course_and_odd_seeds_are_safe() -> void:
	var a := GameData.make_course(12)
	var b := GameData.make_course(12)
	var c := GameData.make_course(13)
	var same := true
	var differs := false
	for i in 40:
		var sa := a.segment(i)
		var sb := b.segment(i)
		var sc := c.segment(i)
		same = same and str(sa["id"]) == str(sb["id"]) and float(sa["centre"]) == float(sb["centre"]) and float(sa["x0"]) == float(sb["x0"])
		differs = differs or str(sa["id"]) != str(sc["id"]) or float(sa["centre"]) != float(sc["centre"])
	ok(same, "seed 12 builds the same 40 pieces twice")
	ok(differs, "seed 13 builds a different course")
	for odd in [0, -5, 2147483647, 99999999999]:
		var g := GameData.make_course(odd)
		var seg := g.segment(30)
		gt(float(seg["x1"]), float(seg["x0"]), "seed %d builds a course too" % odd)
		for i in 31:
			var r := g.rnd(i, 3)
			ok(r >= 0.0 and r < 1.0, "its random numbers stay in range")


func test_the_first_flight_starts_with_three_coached_pieces() -> void:
	var t := FlightFixtures.tuning()
	var c := GameData.make_course(4, true)
	eq(c.tutorial_count(), 3, "three tutorial pieces")
	var ids: Array = []
	var forms: Array = []
	for i in 4:
		ids.append(str(c.segment(i)["id"]))
		forms.append(str(c.segment(i)["form"]))
	eq(ids, ["t_gate", "t_slot", "t_slalom", "open"], "a wide gate, a slot, a slalom, then open air")
	eq(forms.slice(0, 3), ["glider", "dart", "stunt"], "one piece for each fold, in folding order: hold, fold, fold - three interactions")
	eq(str(t["form_order"][0]), "glider", "and a flight starts as the glider the first piece is for")
	eq(float(c.segment(0)["entry"]), float(t["start_alt"]), "the first gate is dead ahead of the throw")
	for i in [1, 2]:
		near(float(c.segment(i)["entry"]), float(c.segment(i - 1)["exit"]), 12.0, "tutorial piece %d comes straight on from the one before" % (i + 1))
	no(bool(c.segment(0)["hint"]), "the first piece needs no fold sign")
	ok(bool(c.segment(1)["hint"]) and bool(c.segment(2)["hint"]), "the other two show which fold to use")
	var plain := GameData.make_course(4, false)
	eq(plain.tutorial_count(), 0, "later flights have no tutorial pieces")
	eq(str(plain.segment(0)["id"]), "open", "and start with a stretch of open air")
	var later := false
	for i in range(1, 40):
		later = later or str(plain.segment(i)["id"]).begins_with("t_")
	no(later, "tutorial pieces never turn up later on")


func test_pieces_ramp_up_and_never_follow_themselves() -> void:
	var seen := {}
	var pieces: Dictionary = GameData.segments["pieces"]
	for c in _courses(_all_seeds()):
		for i in range(1, SEGMENTS):
			var id := str(c.segment(i)["id"])
			seen[id] = int(seen.get(id, 0)) + 1
			ne(id, str(c.segment(i - 1)["id"]), "piece %d does not repeat the one before" % i)
			ge(i, int(pieces[id].get("from", 0)), "%s does not appear before piece %d" % [id, int(pieces[id].get("from", 0))])
	for id in GameData.segments["pool"]:
		gt(float(int(seen.get(str(id), 0))), 20.0, "%s is used (%d times)" % [id, int(seen.get(str(id), 0))])
	# with the tutorial in front, the ramp counts from the end of the tutorial
	var c2 := GameData.make_course(9, true)
	for i in range(4, 12):
		var id2 := str(c2.segment(i)["id"])
		ge(i - 3, int(pieces[id2].get("from", 0)), "after the tutorial, %s still waits its turn" % id2)


func test_everything_fits_inside_the_corridor() -> void:
	var t := FlightFixtures.tuning()
	var height := float(t["world_height"])
	var edge := float(t["edge_margin"])
	var gates := 0
	var stamps := 0
	for c in _courses(_all_seeds()) + _courses([3, 17], true):
		for i in SEGMENTS:
			var seg: Dictionary = c.segment(i)
			var label := "%s (piece %d)" % [seg["id"], i]
			ge(float(seg["entry"]), float(t["line_lo"]) - 0.01, "%s: the line in is not too low" % label)
			le(float(seg["entry"]), float(t["line_hi"]) + 0.01, "%s: the line in is not too high" % label)
			ge(float(seg["exit"]), float(t["line_lo"]) - 0.01, "%s: the line out is not too low" % label)
			le(float(seg["exit"]), float(t["line_hi"]) + 0.01, "%s: the line out is not too high" % label)
			for g in seg["gates"]:
				gates += 1
				ge(float(g["lo"]), edge - 0.01, "%s: the gap starts at least %d px above the floor" % [label, int(edge)])
				le(float(g["hi"]), height - edge + 0.01, "%s: and ends at least %d px below the ceiling" % [label, int(edge)])
				near(float(g["hi"]) - float(g["lo"]), float(g["gap"]), 0.01, "%s: the gap is as wide as authored" % label)
			var last_x1 := float(seg["x0"])
			var first_x0 := float(seg["x1"])
			for o in seg["obstacles"]:
				var rect: Rect2 = o["rect"]
				ge(rect.position.y, -0.01, "%s: obstacle inside the corridor (bottom)" % label)
				le(rect.end.y, height + 0.01, "%s: obstacle inside the corridor (top)" % label)
				gt(rect.size.y, 20.0, "%s: obstacle has a visible size" % label)
				if str(o["kind"]) == "floater":
					ge(rect.position.y, edge - 0.01, "%s: a floater leaves room underneath" % label)
					le(rect.end.y, height - edge + 0.01, "%s: and above" % label)
				last_x1 = maxf(last_x1, rect.end.x)
				first_x0 = minf(first_x0, rect.position.x)
			if not (seg["obstacles"] as Array).is_empty():
				ge(first_x0 - float(seg["x0"]), 300.0, "%s: at least 300 px of run-in before the first obstacle" % label)
				ge(float(seg["x1"]) - last_x1, 150.0, "%s: at least 150 px of clear air after the last one" % label)
			var prev_x1 := -1.0
			for b in seg["bands"]:
				ge(float(b["x0"]), prev_x1, "%s: obstacles come one after another, never side by side" % label)
				prev_x1 = float(b["x1"])
				gt(float(b["hi"]) - float(b["lo"]), 50.0, "%s: every obstacle leaves a way past" % label)
			for w in seg["winds"]:
				ge(float(w["x0"]) - float(seg["x0"]), 300.0, "%s: wind starts after the run-in" % label)
				lt(float(w["x1"]), float(seg["x1"]), "%s: and ends inside its piece" % label)
			for s in seg["stamps"]:
				stamps += 1
				var p: Vector2 = s["pos"]
				ok(p.x > float(seg["x0"]) and p.x < float(seg["x1"]), "%s: stamp inside its piece" % label)
				ok(p.y >= 40.0 and p.y <= height - 40.0, "%s: stamp inside the corridor" % label)
				for o in seg["obstacles"]:
					var box := Rect2(p.x - 14.0, p.y - 14.0, 28.0, 28.0)
					gt(FlightSim.clearance_to(o, box) if (o["rect"] as Rect2).position.x <= box.end.x and (o["rect"] as Rect2).end.x >= box.position.x else 99.0, 0.0,
						"%s: stamp is not inside an obstacle" % label)
	gt(float(gates), 1000.0, "%d gates checked" % gates)
	gt(float(stamps), 5000.0, "%d stamps checked" % stamps)


func test_the_line_never_jumps_further_than_a_plane_can_follow() -> void:
	var t := FlightFixtures.tuning()
	var max_shift := float(t["max_line_shift"])
	var worst := 0.0
	var shortest := 99999.0
	for c in _courses(_all_seeds()) + _courses([3, 17], true):
		var prev_band_end := -1.0
		for i in SEGMENTS:
			var seg: Dictionary = c.segment(i)
			if i > 0:
				var jump := absf(float(seg["entry"]) - float(c.segment(i - 1)["exit"]))
				worst = maxf(worst, jump)
				le(jump, max_shift + 0.01, "piece %d (%s): its line is within %d px of the line out of piece %d" % [i, seg["id"], int(max_shift), i - 1])
			for b in seg["bands"]:
				if prev_band_end >= 0.0 and float(b["x0"]) > prev_band_end and (seg["bands"] as Array)[0] == b:
					shortest = minf(shortest, float(b["x0"]) - prev_band_end)
			if not (seg["bands"] as Array).is_empty():
				prev_band_end = float((seg["bands"] as Array)[(seg["bands"] as Array).size() - 1]["x1"])
	ok(true, "largest line change between pieces: %d px; shortest run between one piece's last obstacle and the next piece's first: %d px" % [int(worst), int(shortest)])
	# plain kinematics, independent of the reference pilot: every fold can make the largest
	# line change in the shortest run, at its top speed, with its turn lag paid for
	for form in FlightFixtures.forms():
		var f: Dictionary = t["forms"][form]
		var top_speed := float(t["base_speed_end"]) * float(f["speed"])
		var seconds := shortest / top_speed
		var lag := (float(f["climb"]) + float(f["sink"])) / float(f["turn"])
		gt(float(f["climb"]) * (seconds - lag), max_shift, "%s can climb %d px in the %.1f s the shortest run lasts at top speed" % [form, int(float(f["climb"]) * (seconds - lag)), seconds])
		gt(float(f["sink"]) * (seconds - lag), max_shift, "%s can come down %d px in that time" % [form, int(float(f["sink"]) * (seconds - lag))])


func test_scenery_changes_every_eight_pieces_and_both_motifs_appear() -> void:
	var t := FlightFixtures.tuning()
	var every := int(t["segments_per_motif"])
	var c := GameData.make_course(6)
	for i in every:
		eq(str(c.segment(i)["motif"]), "living", "piece %d is in the living room" % i)
	for i in range(every, every * 2):
		eq(str(c.segment(i)["motif"]), "city", "piece %d is out over the city" % i)
	eq(str(c.segment(every * 2)["motif"]), "living", "and then indoors again")
	var city := GameData.make_course(6, false, "city")
	eq(str(city.segment(0)["motif"]), "city", "a flight from the Rooftops starts over the city")
	eq(str(city.segment(every)["motif"]), "living", "and flies in through a window later")
	eq(str(c.segment(3)["id"]), str(city.segment(3)["id"]), "the scenery does not change the course itself")
	var first := GameData.make_course(6, true)
	for i in every + 3:
		eq(str(first.segment(i)["motif"]), "living", "first flight: the tutorial does not shorten the living room (piece %d)" % i)
	eq(str(first.segment(every + 3)["motif"]), "city", "first flight: the city comes after eight pieces of real flying")
	eq(str(GameData.make_course(6, false, "moon").segment(0)["motif"]), "living", "an unknown motif falls back to the living room")


func test_launch_content_is_all_present() -> void:
	var t := FlightFixtures.tuning()
	eq((t["form_order"] as Array).size(), 3, "three folds")
	for form in FlightFixtures.forms():
		var f: Dictionary = t["forms"][form]
		for key in ["name", "speed", "climb", "sink", "turn", "wind", "half_h", "half_w", "text"]:
			ok(f.has(key), "%s has %s" % [form, key])
		gt(String(f["text"]).length(), 10, "%s is described for the player" % form)
	var obstacle_kinds := {}
	var wind_kinds := {}
	for id in GameData.segments["pool"] + GameData.segments["tutorial"]:
		ok((GameData.segments["pieces"] as Dictionary).has(id), "piece %s exists" % id)
		var seg := CourseGen.build_segment(t, GameData.segments["pieces"][id], 0, 0.0, 350.0, str(id), "living")
		for o in seg["obstacles"]:
			obstacle_kinds[str(o["kind"])] = true
		for w in seg["winds"]:
			wind_kinds[str(w["kind"])] = true
		var hinted := str(seg["form"])
		ok(hinted.is_empty() or (t["forms"] as Dictionary).has(hinted), "%s suggests a real fold" % id)
		ok(not bool(seg["hint"]) or not hinted.is_empty(), "%s only shows a sign if it has a fold to suggest" % id)
	eq(obstacle_kinds.size(), 3, "three kinds of obstacle: %s" % str(obstacle_kinds.keys()))
	var wk: Array = wind_kinds.keys()
	wk.sort()
	eq(wk, ["headwind", "updraft"], "two wind events")
	eq((GameData.segments["tutorial"] as Array).size(), 3, "a three-piece form mastery tutorial")
	eq(Progress.items_in("dest").size(), 2, "two destinations")
	var motifs := {}
	for item in Progress.items_in("dest"):
		motifs[str(item["motif"])] = true
		ok(CourseGen.MOTIFS.has(str(item["motif"])), "%s uses a real motif" % item["id"])
	eq(motifs.size(), 2, "one for each environment motif")
	eq(Progress.items_in("paper").size(), 3, "three paper skins")
	eq(Progress.items_in("trail").size(), 3, "three trails")
	ge(GameData.postcards().size(), 6, "a shelf of flight postcards (%d)" % GameData.postcards().size())
	for slot in Progress.SLOT_LISTS:
		var free := 0
		for item in Progress.items_in(slot):
			ok(item.has("name") and item.has("cost") and item.has("text"), "%s is complete" % item["id"])
			if int(item["cost"]) == 0:
				free += 1
				ok(Progress.FREE_IDS.has(str(item["id"])), "%s is owned from the start" % item["id"])
		eq(free, 1, "exactly one free %s" % slot)
	for pc in GameData.postcards():
		gt(int(pc["need"]), 0, "%s has a goal" % pc["id"])
		ok(String(pc["stat"]).begins_with("best_at:") or Progress.DEFAULTS.has(str(pc["stat"])), "%s counts a number the save really holds (%s)" % [pc["id"], pc["stat"]])


func test_the_reference_pilot_flies_every_course() -> void:
	var t := FlightFixtures.tuning()
	var pieces := 0
	var tightest := 9999.0
	for seed_value in [1, 5, 9, 14, 18, 23, 27, 32, 36, 40]:
		for tutorial in [false, true]:
			if tutorial and seed_value % 2 == 0:
				continue
			var s := FlightSim.new(t, GameData.make_course(seed_value, tutorial), 0)
			var bot := FlightAutopilot.new(s)
			var ticks := 0
			while not s.dead and s.max_segment < 40 and ticks < 200000:
				bot.act()
				s.step()
				ticks += 1
				for key in s._clearance:
					tightest = minf(tightest, float(s._clearance[key]))
			no(s.dead, "seed %d%s: %s" % [seed_value, " with tutorial" if tutorial else "", "flew 40 pieces" if not s.dead else
				"crashed into %s in piece %d (%s) as the %s" % [s.death_reason, s.max_segment, s.course.segment(s.max_segment)["id"], s.death_form]])
			eq(s.bounces_used, 0, "seed %d: without a single bump" % seed_value)
			pieces += s.max_segment
	ge(pieces, 15 * 40, "%d pieces flown" % pieces)
	gt(tightest, 2.0, "the closest it ever came to anything was %.1f px" % tightest)


func test_t04_no_wind_zone_dooms_any_fold_on_real_courses() -> void:
	var t := FlightFixtures.tuning()
	var zones := {}
	for form in FlightFixtures.forms():
		zones[form] = 0
		for seed_value in [2, 8, 15, 21, 29, 37]:
			var c := GameData.make_course(seed_value)
			var s := FlightSim.new(t, c, 0)
			s.practice = true  # a bump elsewhere must not hide what happens in the wind
			var bot := FlightAutopilot.new(s)
			bot.fixed_form = form  # one shape for the whole flight
			var bumps_in_wind := 0
			var ticks := 0
			while s.max_segment < 40 and ticks < 300000:
				bot.act()
				s.step()
				ticks += 1
				for e in s.events:
					if str(e["type"]) == "wind":
						zones[form] = int(zones[form]) + 1
					elif str(e["type"]) == "bounce":
						var seg := c.segment(c.index_at(s.x))
						var before: Dictionary = c.segment(int(seg["i"]) - 1) if int(seg["i"]) > c.first_index() else {}
						if not (seg["winds"] as Array).is_empty() or (not before.is_empty() and not (before["winds"] as Array).is_empty()):
							bumps_in_wind += 1
							fail("%s-only pilot, seed %d: bumped the %s in %s (piece %d) at x %d" % [form, seed_value, e["kind"], seg["id"], int(seg["i"]), int(s.x - float(seg["x0"]))])
				s.events.clear()
			eq(bumps_in_wind, 0, "%s-only pilot, seed %d: no bump in or straight after any wind" % [form, seed_value])
		gt(float(int(zones[form])), 20.0, "the %s-only pilot flew through %d wind zones" % [form, int(zones[form])])


func test_memory_stays_bounded_on_very_long_flights() -> void:
	var t := FlightFixtures.tuning()
	var s := FlightSim.new(t, GameData.make_course(3), 0)
	s.practice = true
	var bot := FlightAutopilot.new(s)
	var biggest_window := 0
	var biggest_books := 0
	var ticks := 0
	while s.max_segment < 200 and ticks < 400000:
		bot.act()
		s.step()
		s.events.clear()
		ticks += 1
		biggest_window = maxi(biggest_window, s.course.window_size())
		biggest_books = maxi(biggest_books, s._passed.size() + s._taken.size() + s._clearance.size() + s._soared.size())
	eq(s.max_segment, 200, "flew 200 pieces (%d m)" % s.meters)
	le(biggest_window, 6, "the course never keeps more than %d pieces in memory" % biggest_window)
	le(biggest_books, 400, "and the bookkeeping stays small (%d entries at most)" % biggest_books)
	eq(s.course.first_index(), 198, "old pieces are dropped as the plane moves on")
