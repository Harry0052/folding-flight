extends SceneTree
## Course sweep: every pooled course is flown for `pieces` pieces by the
## reference pilot (which folds to the form each piece suggests), and again by
## three pilots that never fold at all - one for each form - to show that no
## wind zone dooms any fold. A full sweep is written to docs/course_report.txt.
## Exit status is non-zero if the reference pilot touches anything, or if a
## single-form pilot is bumped in or straight after a wind zone.
##   godot --headless --path . --script res://tools/course_report.gd -- --pieces=60


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	GameData.load_all()
	var t := GameData.tuning
	var pieces := 60
	var seeds := int(t["seed_pool"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pieces="):
			pieces = int(a.trim_prefix("--pieces="))
		elif a.begins_with("--seeds="):
			seeds = int(a.trim_prefix("--seeds="))
	var t0 := Time.get_ticks_msec()
	var problems: PackedStringArray = []

	# 1. the reference pilot, both starting motifs (the scenery does not change the course, so one pass covers both)
	var closest: Array[float] = []
	var stamps := 0
	var stamps_seen := 0
	var metres := 0
	var folds := 0
	var worst_shift := 0.0
	var used := {}
	for seed_value in range(1, seeds + 1):
		for tutorial in [false, true]:
			if tutorial and seed_value > 4:
				continue
			var c := GameData.make_course(seed_value, tutorial)
			var s := FlightSim.new(t, c, 0)
			var bot := FlightAutopilot.new(s)
			bot.collect = true
			var tightest := 9999.0
			var last_piece := -1
			while not s.dead and s.max_segment < pieces and s.tick < 600000:
				bot.act()
				s.step()
				for key in s._clearance:
					tightest = minf(tightest, float(s._clearance[key]))
				if s.max_segment != last_piece:
					last_piece = s.max_segment
					var seg := c.segment(last_piece)
					used[str(seg["id"])] = int(used.get(str(seg["id"]), 0)) + 1
					stamps_seen += (seg["stamps"] as Array).size()
					if last_piece > c.first_index():
						worst_shift = maxf(worst_shift, absf(float(seg["entry"]) - float(c.segment(last_piece - 1)["exit"])))
				s.events.clear()
			closest.append(tightest)
			stamps += s.stamps
			metres += s.meters
			folds += s.folds
			if s.dead or s.bounces_used > 0 or s.max_segment < pieces:
				var seg2 := c.segment(c.index_at(s.x))
				problems.append("reference pilot, seed %d%s: %s in piece %d [%s] as the %s after %d m" % [seed_value, " (first flight)" if tutorial else "",
					"crashed into the %s" % s.death_reason if s.dead else "bumped %d time(s)" % s.bounces_used, int(seg2["i"]), seg2["id"], s.form_id(), s.meters])
	closest.sort()

	# 2. pilots that never fold: whatever shape the plane is in, wind must not force a crash
	var zones := {}
	var wind_bumps := {}
	var other_bumps := {}
	for form in t["form_order"]:
		zones[form] = 0
		wind_bumps[form] = 0
		other_bumps[form] = {}
		for seed_value in range(1, seeds + 1):
			var c2 := GameData.make_course(seed_value)
			var s2 := FlightSim.new(t, c2, 0)
			s2.practice = true  # a bump elsewhere must not end the flight before the next wind zone
			var bot2 := FlightAutopilot.new(s2)
			bot2.fixed_form = str(form)
			while s2.max_segment < pieces and s2.tick < 900000:
				bot2.act()
				s2.step()
				for e in s2.events:
					if str(e["type"]) == "wind":
						zones[form] = int(zones[form]) + 1
					elif str(e["type"]) == "bounce":
						var seg3 := c2.segment(c2.index_at(s2.x))
						var before: Dictionary = c2.segment(int(seg3["i"]) - 1) if int(seg3["i"]) > c2.first_index() else {}
						if not (seg3["winds"] as Array).is_empty() or (not before.is_empty() and not (before["winds"] as Array).is_empty()):
							wind_bumps[form] = int(wind_bumps[form]) + 1
							problems.append("%s-only pilot, seed %d: bumped the %s in [%s] (piece %d), in or straight after wind" % [form, seed_value, e["kind"], seg3["id"], int(seg3["i"])])
						else:
							other_bumps[form][str(seg3["id"])] = int(other_bumps[form].get(str(seg3["id"]), 0)) + 1
				s2.events.clear()

	var names: Array = used.keys()
	names.sort()
	var usage: PackedStringArray = []
	for n in names:
		usage.append("%s %d" % [n, int(used[n])])
	var lines: PackedStringArray = [
		"Folding Flight - course sweep",
		"%s, %s" % [Engine.get_version_info()["string"], Time.get_datetime_string_from_system(true)],
		"Every pooled course (%d seeds, plus 4 first-flight courses with the tutorial pieces) is flown for %d pieces by the" % [seeds, pieces],
		"reference pilot, which steers for the middle of each gap and folds to the form each piece suggests.",
		"Then three pilots that never fold fly the same courses, one in each form, to show wind cannot force a crash.",
		"",
	]
	for p in problems:
		lines.append(p)
	lines.append("COURSES: %d flown by the reference pilot, %d crashes or bumps, %d km flown, %d folds, closest pass to an obstacle: median %d px / tightest %d px, largest line change between pieces %d px (limit %d), %d of %d stamps collected" % [
		closest.size(), problems.size() - int(wind_bumps["glider"]) - int(wind_bumps["dart"]) - int(wind_bumps["stunt"]), metres / 1000, folds,
		int(closest[closest.size() / 2]), int(closest[0]), int(worst_shift), int(float(t["max_line_shift"])), stamps, stamps_seen])
	lines.append("PIECES USED: %s" % ", ".join(usage))
	for form in t["form_order"]:
		var elsewhere: PackedStringArray = []
		for id in other_bumps[form]:
			elsewhere.append("%s %d" % [id, int(other_bumps[form][id])])
		lines.append("WIND, %s only: %d wind zones flown without folding, %d bumps in or straight after wind (bumps elsewhere, where another fold is suggested: %s)" % [
			form, int(zones[form]), int(wind_bumps[form]), ", ".join(elsewhere) if not elsewhere.is_empty() else "none"])
	lines.append("sweep %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	for l in lines:
		print(l)
	if pieces >= 60 and seeds >= int(t["seed_pool"]):  # only a full sweep replaces the stored report
		var f := FileAccess.open("res://docs/course_report.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(lines) + "\n")
			f.close()
	quit(1 if not problems.is_empty() else 0)
