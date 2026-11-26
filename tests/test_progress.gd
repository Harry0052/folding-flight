extends TestCase
## The stamp album and the rest of the save: flights pay out exactly once,
## unlocks, postcards, resume, and repair of bad data.


func _fresh() -> Dictionary:
	GameData.ensure_loaded()
	var d: Dictionary = Progress.DEFAULTS.duplicate(true)
	d["settings"] = {"music": 0.7, "sfx": 1.0, "haptics": true, "reduced_motion": false, "large_text": false, "flight_assist": true, "left_handed": false}
	d["tutorial_complete"] = false
	d["completed_level_ids"] = []
	return d


## Flies the reference pilot until `segments` pieces are behind it, then drops the controls.
func _fly_and_crash(session: RunSession, d: Dictionary, segments: int) -> void:
	var bot := FlightAutopilot.new(session.sim)
	bot.collect = true
	for i in 60000:
		if session.sim.dead or session.sim.max_segment >= segments:
			break
		bot.act()
		session.sim.step()
		session.maybe_checkpoint(d)
	session.sim.set_hold(false)
	session.sim.bounces_left = 0
	for i in 3000:
		if session.sim.dead:
			break
		session.sim.step()


func test_stamps_are_banked_exactly_once_and_survive_a_restart() -> void:
	var path := temp_path("album")
	var store := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	eq(store.load_data(), SaveStore.STATUS_NEW, "first launch starts from defaults")
	var d := store.data
	var session := RunSession.start_new(d)
	_fly_and_crash(session, d, 6)
	var sim := session.sim
	ok(sim.dead, "the flight ends (%s)" % sim.death_reason)
	gt(float(sim.stamps), 5.0, "with stamps collected (%d)" % sim.stamps)
	eq(int(d["stamps"]), 0, "nothing is banked while the flight is still going")
	var receipt := session.finish(d)
	ok(bool(receipt["banked"]), "the finished flight is banked")
	eq(int(receipt["stamps"]), sim.stamps, "every stamp reaches the album")
	eq(int(d["stamps"]), sim.stamps, "the album has them")
	eq(int(d["lifetime_stamps"]), sim.stamps, "and the lifetime count")
	eq(int(d["best_distance"]), sim.meters, "best distance recorded")
	eq(int(d["best_score"]), sim.score, "best score recorded")
	eq(int(d["total_folds"]), sim.folds, "folds counted")
	eq(int(d["total_flights"]), 1, "one flight counted")
	ok(bool(receipt["new_best"]), "a first flight is a new best")
	# exactly once
	eq(session.finish(d), receipt, "finishing twice returns the same receipt")
	no(bool(Progress.bank_run(d, session.summary())["banked"]), "banking the summary again is refused")
	no(bool(Progress.bank_interrupted(d)["banked"]), "the closed session cannot be banked as an interrupted flight")
	eq(int(d["stamps"]), sim.stamps, "the album holds each stamp exactly once")
	eq(int(d["total_flights"]), 1, "still one flight")
	# after the app restarts
	ok(store.save_data(), "saved")
	var again := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	again.sanitize_fn = Progress.sanitize
	eq(again.load_data(), SaveStore.STATUS_OK, "clean load after restart")
	eq(int(again.data["stamps"]), sim.stamps, "the stamps survived the restart")
	eq(int(again.data["best_distance"]), sim.meters, "so did the best distance")
	ok(Progress.has_postcard(again.data, "pc_first"), "and the Maiden Flight postcard")
	no(Progress.has_resumable_session(again.data), "a finished flight is not offered for resuming")
	store.delete_files()


func test_a_flight_closed_mid_air_resumes_and_still_pays_out_once() -> void:
	var path := temp_path("resume")
	var store := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	var d := store.data
	var session := RunSession.start_new(d)
	var bot := FlightAutopilot.new(session.sim)
	bot.collect = true
	var saves := 0
	for i in 60000:
		if session.sim.max_segment >= 5:
			break
		bot.act()
		session.sim.step()
		if session.maybe_checkpoint(d):
			saves += 1
	eq(saves, 5, "a checkpoint for each new piece")
	no(session.maybe_checkpoint(d), "and none in between")
	var at_close := session.sim.checkpoint()
	gt(float(int(at_close["stamps"])), 3.0, "stamps in hand when the app closes (%d)" % int(at_close["stamps"]))
	ok(store.save_data(), "saved as the app goes to the background")
	# the app is killed; next launch
	var next := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	next.sanitize_fn = Progress.sanitize
	eq(next.load_data(), SaveStore.STATUS_OK, "loads")
	var d2 := next.data
	ok(Progress.has_resumable_session(d2), "the flight is offered for resuming")
	eq(int(d2["stamps"]), 0, "its stamps are not banked yet")
	var resumed := RunSession.resume(d2)
	ok(resumed.resumed, "resumed")
	eq(resumed.run_id, session.run_id, "the same flight")
	eq(resumed.sim.stamps, int(at_close["stamps"]), "with its stamps")
	eq(resumed.sim.meters, int(at_close["meters"]), "its distance")
	eq(resumed.sim.max_segment, 5, "in the piece it had reached")
	eq(str(resumed.course.segment(5)["id"]), str(session.course.segment(5)["id"]), "on the same course")
	eq(resumed.sim.form_id(), "glider", "thrown again as the glider")
	_fly_and_crash(resumed, d2, 8)
	var receipt := resumed.finish(d2)
	ok(bool(receipt["banked"]), "the resumed flight is banked when it ends")
	eq(int(d2["stamps"]), resumed.sim.stamps, "once, with everything collected before and after the break")
	ge(resumed.sim.stamps, int(at_close["stamps"]), "nothing collected before the break was lost")
	eq(int(d2["total_flights"]), 1, "and it counts as one flight")
	# closing the app and then starting a new flight instead banks the old one first
	var d3 := _fresh()
	var lost := RunSession.start_new(d3)
	var bot3 := FlightAutopilot.new(lost.sim)
	bot3.collect = true
	for i in 60000:
		if lost.sim.max_segment >= 4:
			break
		bot3.act()
		lost.sim.step()
		lost.maybe_checkpoint(d3)
	var held := int(d3["session"]["stamps"])
	gt(float(held), 0.0, "the abandoned flight had %d stamps at its last checkpoint" % held)
	var fresh := RunSession.start_new(d3)
	eq(int(d3["stamps"]), held, "starting a new flight banks the abandoned one")
	eq(int(d3["total_flights"]), 1, "as a flight")
	ne(fresh.run_id, lost.run_id, "and the new flight is a different one")
	no(bool(lost.finish(d3)["banked"]), "the abandoned flight cannot pay out a second time")
	eq(int(d3["stamps"]), held, "so the stamps are there exactly once")
	store.delete_files()


func test_the_first_flight_is_practice_and_is_not_checkpointed() -> void:
	var d := _fresh()
	var session := RunSession.start_new(d, true)
	ok(session.sim.practice, "the first flight forgives every bump")
	ok(bool(d["session"]["lead"]), "the save remembers that this course starts with the tutorial")
	eq(session.course.tutorial_count(), 3, "three coached pieces")
	no(session.past_tutorial(), "not past them yet")
	var bot := FlightAutopilot.new(session.sim)
	for i in 60000:
		if session.past_tutorial():
			break
		bot.act()
		session.sim.step()
		no(session.maybe_checkpoint(d), "no checkpoints during the tutorial")
	ok(session.past_tutorial(), "the pilot gets through the tutorial")
	eq(session.sim.folds, 2, "having folded twice: glider, dart, stunt")
	session.end_tutorial()
	no(session.sim.practice, "after it, bumps count")
	eq(session.sim.bounces_left, 1, "with the assist bounce still in hand")
	for i in 2000:
		bot.act()
		session.sim.step()
		if session.maybe_checkpoint(d):
			break
	ge(int(d["session"]["segment"]), 3, "and checkpoints begin with the first piece after the tutorial")
	ok(Progress.has_resumable_session(d), "from then on the flight can be resumed")
	var resumed := RunSession.resume(d)
	eq(resumed.course.tutorial_count(), 3, "a resume rebuilds the same course, tutorial pieces included")
	no(resumed.sim.practice, "but is not practice any more")


func test_buying_and_equipping() -> void:
	var d := _fresh()
	eq(Progress.purchase(d, "paper_graph"), "poor", "no stamps, no graph paper")
	no(Progress.equip(d, "paper_graph"), "and it cannot be used")
	ok(Progress.affordable_item(d).is_empty(), "nothing is affordable yet")
	d["stamps"] = 40
	eq(str(Progress.affordable_item(d)["id"]), "trail_dots", "the cheapest affordable thing is pointed out")
	eq(Progress.purchase(d, "paper_graph"), "ok", "30 stamps buy the graph paper")
	eq(int(d["stamps"]), 10, "and are spent")
	eq(Progress.purchase(d, "paper_graph"), "owned", "it cannot be bought twice")
	eq(int(d["stamps"]), 10, "or charged twice")
	eq(Progress.purchase(d, "paper_gold_leaf"), "unknown", "unknown things cannot be bought")
	ok(Progress.equip(d, "paper_graph"), "an owned paper can be used")
	eq(str(d["equipped"]["paper"]), "paper_graph", "in the paper slot")
	eq(str(d["equipped"]["trail"]), "trail_none", "without touching the trail")
	eq(str(Progress.equipped_item(d, "paper")["name"]), "Graph Paper", "and is what the plane is made of")
	no(Progress.equip(d, "dest_city"), "an unowned destination cannot be chosen")
	d["stamps"] = 90
	eq(Progress.purchase(d, "dest_city"), "ok", "90 stamps open the Rooftops")
	ok(Progress.equip(d, "dest_city"), "which can then be chosen")
	var session := RunSession.start_new(d)
	eq(session.dest, "dest_city", "the next flight leaves from there")
	eq(str(session.course.segment(0)["motif"]), "city", "over the city")
	eq(str(d["session"]["dest"]), "dest_city", "and the save remembers where it started")
	eq((d["unlocked_content_ids"] as Array).count("dest_city"), 1, "owned once")


func test_postcards_are_earned_once_from_real_records() -> void:
	var d := _fresh()
	var first := Progress.bank_run(d, {"run_id": Progress.begin_run(d), "score": 300, "meters": 210, "stamps": 12, "folds": 9, "best_combo": 1, "dest": "dest_living"})
	var ids: Array = []
	for pc in first["postcards"]:
		ids.append(str(pc["id"]))
	ids.sort()
	eq(ids, ["pc_first", "pc_rug"], "a 210 m first flight earns Maiden Flight and Across the Rug")
	var second := Progress.bank_run(d, {"run_id": Progress.begin_run(d), "score": 100, "meters": 220, "stamps": 3, "folds": 4, "best_combo": 3, "dest": "dest_living"})
	ids.clear()
	for pc in second["postcards"]:
		ids.append(str(pc["id"]))
	eq(ids, ["pc_combo"], "the next flight earns only what is new: the x3 combo card")
	eq((d["postcards"] as Array).size(), 3, "three cards on the shelf")
	eq((d["postcards"] as Array).count("pc_first"), 1, "none of them twice")
	ok(bool(second["new_best"]), "220 m beats 210 m")
	eq(int(d["best_score"]), 300, "the best score is kept separately")
	# progress shown on the shelf
	var stamps_card := GameData.postcard("pc_stamps")
	eq(Progress.postcard_progress(d, stamps_card), 15, "Stamp Collector shows 15 of 80")
	var folds_card := GameData.postcard("pc_folds")
	eq(Progress.postcard_progress(d, folds_card), 13, "Origami Hands shows 13 of 100")
	# the city card only counts flights that started there
	var third := Progress.bank_run(d, {"run_id": Progress.begin_run(d), "score": 900, "meters": 450, "stamps": 70, "folds": 90, "best_combo": 2, "dest": "dest_living"})
	ids.clear()
	for pc in third["postcards"]:
		ids.append(str(pc["id"]))
	ids.sort()
	eq(ids, ["pc_folds", "pc_stamps", "pc_window"], "450 m from the living room: the window, fold and stamp cards, not Skyline")
	no(Progress.has_postcard(d, "pc_city"), "Skyline is not earned from the living room")
	var fourth := Progress.bank_run(d, {"run_id": Progress.begin_run(d), "score": 500, "meters": 310, "stamps": 5, "folds": 5, "best_combo": 1, "dest": "dest_city"})
	eq(str(fourth["postcards"][0]["id"]), "pc_city", "310 m from the Rooftops earns Skyline")
	eq(Progress.stat_value(d, "best_at:dest_city"), 310, "the best from the Rooftops is kept on its own")
	eq(Progress.stat_value(d, "best_at:dest_living"), 450, "next to the best from the living room")
	no(bool(fourth["new_best"]), "and 310 m is not a new overall best")
	# a refused (duplicate) bank earns nothing
	var dup := Progress.bank_run(d, {"run_id": 1, "score": 99999, "meters": 99999, "stamps": 999, "folds": 999, "best_combo": 9, "dest": "dest_living"})
	no(bool(dup["banked"]), "an old run id is refused")
	ok((dup["postcards"] as Array).is_empty(), "and earns no postcards")
	no(Progress.has_postcard(d, "pc_avenue"), "so no 800 m card appears")


func test_sanitize_repairs_bad_save_data() -> void:
	var d := _fresh()
	d["stamps"] = -40
	d["lifetime_stamps"] = 95
	d["best_distance"] = 820
	d["best_combo"] = -2
	d["best_by_dest"] = {"dest_city": 330.0, "dest_moon": 5, "dest_living": "far", "paper_plain": 9}
	d["postcards"] = ["pc_first", "pc_first", "pc_made_up", 7]
	d["equipped"]["paper"] = "paper_gold_leaf"
	d["equipped"]["trail"] = "paper_graph"  # wrong slot
	d["equipped"]["dest"] = "dest_city"     # not owned
	d["unlocked_content_ids"] = ["paper_graph"]
	d["session"]["active"] = true
	d["session"]["run_id"] = 0
	d["session"]["segment"] = -3
	d["session"]["dest"] = "dest_nowhere"
	d["next_run_id"] = -4
	d["total_flights"] = 3
	Progress.sanitize(d)
	eq(int(d["stamps"]), 0, "negative stamps are clamped")
	eq(int(d["lifetime_stamps"]), 95, "valid counts are kept")
	eq(int(d["best_combo"]), 0, "negative bests are clamped")
	eq(d["best_by_dest"], {"dest_city": 330}, "bests for unknown places or with bad values are dropped")
	for id in Progress.FREE_IDS:
		ok(Progress.owns(d, id), "%s is restored" % id)
	ok(Progress.owns(d, "paper_graph"), "what was really owned is kept")
	eq(str(d["equipped"]["paper"]), "paper_plain", "an unknown paper is replaced")
	eq(str(d["equipped"]["trail"]), "trail_none", "an item in the wrong slot is replaced")
	eq(str(d["equipped"]["dest"]), "dest_living", "a destination that is not owned is replaced")
	var cards: Array = d["postcards"]
	eq(cards.count("pc_first"), 1, "duplicate postcards are merged")
	no(cards.has("pc_made_up") or cards.has(7), "unknown postcards are dropped")
	for id in ["pc_rug", "pc_window", "pc_avenue", "pc_stamps", "pc_city"]:
		ok(cards.has(id), "%s is on the shelf because the records have earned it" % id)
	no(cards.has("pc_folds"), "and nothing the records have not earned")
	no(bool(d["session"]["active"]), "a session with no valid run id is closed")
	eq(int(d["session"]["segment"]), 0, "session counters are clamped")
	eq(str(d["session"]["dest"]), "dest_living", "session destination repaired")
	ge(int(d["next_run_id"]), 1, "run ids stay positive")
	var session := RunSession.start_new(d)
	ok(session.sim != null and not session.sim.dead, "and the game starts from the repaired save")
	# a garbage file on disk falls back to defaults without crashing
	var path := temp_path("garbage")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{\"stamps\": \"lots\", \"postcards\": {\"a\": 1}, \"session\": 5, \"equipped\": []")
	f.close()
	var store := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	eq(int(store.data["stamps"]), 0, "a broken file gives a clean album")
	ok(Progress.owns(store.data, "paper_plain"), "with the free paper")
	store.delete_files()


func test_settings_reach_the_simulation() -> void:
	var t := FlightFixtures.tuning()
	var d := _fresh()
	d["settings"]["flight_assist"] = true
	var helped := RunSession.start_new(d)
	eq(helped.sim.bounces_left, int(t["assist_bounces"]), "assist on: one warning bounce")
	no(helped.sim.practice, "an ordinary flight is not practice")
	d["settings"]["flight_assist"] = false
	var plain := RunSession.start_new(d)
	eq(plain.sim.bounces_left, 0, "assist off: none")
	var first := RunSession.start_new(d, true)
	ok(first.sim.practice, "the first flight is practice even with the assist off")
	first.end_tutorial()
	no(first.sim.practice, "until the tutorial ends")
	eq(first.sim.bounces_left, 0, "and then the assist setting applies")
	# seeds come from a fixed pool, so every course a player meets has been swept
	var seeds := {}
	for run_id in range(1, 200):
		var seed_value := Progress.seed_for_run(run_id)
		ok(seed_value >= 1 and seed_value <= int(t["seed_pool"]), "run %d uses a pooled seed" % run_id)
		seeds[seed_value] = true
	eq(seeds.size(), int(t["seed_pool"]), "and every pooled seed gets used")
