extends TestCase
## Boots the real main scene headless and walks the whole screen flow:
## BOOT -> HOME -> TUTORIAL -> PLAYING -> PAUSED -> PLAYING -> RESULTS -> PLAYING -> HOME.
## Checks that transitions are idempotent, that the flight answers real touch
## events (blueprint T03), that the first flight cannot be lost, that pausing
## freezes the flight, that a finished flight pays out exactly once, that a
## restart clears the fold state (T05) and that a saved flight resumes.


func _wait(cond: Callable, max_frames: int = 1800) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())


## A real touch event, delivered to the game screen's input handler.
func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	App.current.call("_unhandled_input", ev)


func test_full_screen_flow_and_state_machine() -> void:
	Save.path_override = temp_path("flow")
	App.reset_for_tests()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	add(main)
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "boots to HOME")
	eq(App.screen_name, "home", "home screen is showing")
	ok(App.state_log.has("BOOT>HOME"), "BOOT>HOME transition recorded")

	# settings persist
	Save.set_setting("reduced_motion", true)
	Save.set_setting("sfx", 0.25)
	Save.set_setting("flight_assist", false)
	Save.set_setting("left_handed", true)
	ok(Save.flush(), "settings flushed to disk")
	var reread := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	reread.load_data()
	eq(bool(reread.data["settings"]["reduced_motion"]), true, "reduced-motion setting survives a reload")
	near(float(reread.data["settings"]["sfx"]), 0.25, 0.001, "volume setting survives a reload")
	eq(bool(reread.data["settings"]["flight_assist"]), false, "flight-assist setting survives a reload")
	eq(bool(reread.data["settings"]["left_handed"]), true, "left-handed setting survives a reload")
	Save.set_setting("reduced_motion", false)
	Save.set_setting("flight_assist", true)
	Save.set_setting("left_handed", false)

	# first flight: practice, where a bump is never a game over
	var navs := App.nav_count
	App.go("game", {})
	App.go("game", {})
	App.go("home")
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "game screen loaded")
	eq(App.nav_count, navs + 1, "repeated go() calls during a transition are ignored")
	eq(App.state, "TUTORIAL", "a first flight starts in TUTORIAL")
	var sim: FlightSim = App.current.get("sim")
	ok(sim != null and not sim.dead and sim.practice, "a live practice flight is ready")
	eq(sim.form_id(), "glider", "as the glider")
	var before := sim.tick
	await frames(30)
	eq(sim.tick, before, "the flight does not start under the onboarding card")
	ok(App.top_modal() != null, "the onboarding card is showing")
	App.top_modal().close("go")
	ok(await _wait(func() -> bool: return sim.tick > 20), "closing the card throws the plane")

	# T03: the flight answers real touch events, two thumbs at once
	var hud: GameHud = App.current.get("hud")
	var open_air := Vector2(120, 420)
	var fold_at := hud.fold_button().get_center()
	var alt0 := sim.alt
	_touch(0, open_air, true)
	ok(sim.holding, "T03: a finger down anywhere holds the climb")
	await frames(20)
	gt(sim.alt, alt0 + 5.0, "T03: and the plane climbs")
	_touch(1, fold_at, true)
	eq(sim.form_id(), "dart", "T03: a second finger on FOLD folds to the dart")
	ok(sim.holding, "T03: without letting go of the climb")
	_touch(1, fold_at, false)
	ok(sim.holding, "T03: lifting the fold finger keeps the climb held")
	_touch(0, open_air, false)
	no(sim.holding, "T03: lifting the hold finger lets go")
	await frames(45)
	lt(sim.va, 0.0, "T03: and the plane sinks")
	# T02 in the scene: FOLD works again after the cooldown, and a double tap folds only once
	_touch(1, fold_at, true)
	_touch(1, fold_at, false)
	_touch(1, fold_at, true)
	_touch(1, fold_at, false)
	eq(sim.form_id(), "stunt", "a double tap on FOLD folds once: the second tap falls in the cooldown")
	eq(sim.folds, 2, "two folds so far")
	await frames(2)
	eq(hud.form_id, "stunt", "the HUD names the fold the plane is in")

	# hands off during practice: the plane touches down, bounces, and the flight goes on
	ok(await _wait(func() -> bool: return sim.bounces_used >= 1, 1500), "hands off, the plane comes down and bounces")
	no(sim.dead, "no game over while learning")
	eq(App.state, "TUTORIAL", "still TUTORIAL")
	eq(App.screen_name, "game", "still on the game screen")
	eq(int(Save.data["total_flights"]), 0, "nothing was banked")
	App.current.set("autoplay", true)
	ok(await _wait(func() -> bool: return App.state == "PLAYING", 4200), "flying past the three coached pieces hands over to PLAYING")
	ok(bool(Save.data["tutorial_complete"]), "tutorial completion is recorded")
	no(sim.practice, "bumps count from here on")
	ok(await _wait(func() -> bool: return sim.max_segment >= 5 and sim.stamps >= 3, 4200), "the flight goes on, collecting stamps")

	# pause freezes the flight; pausing twice shows one menu; resume continues
	App.pause()
	App.pause()
	eq(App.state, "PAUSED", "pause() enters PAUSED")
	eq(App.modal_count(), 1, "pausing twice opens only one pause menu")
	ok(tree.paused, "the scene tree is paused")
	var frozen := sim.tick
	var frozen_x := sim.x
	await frames(90)
	eq(sim.tick, frozen, "no simulation ticks while paused")
	eq(sim.x, frozen_x, "the plane does not move while the menu is open")
	App.resume()
	App.resume()
	ok(await _wait(func() -> bool: return App.state == "PLAYING" and not tree.paused), "resume() returns to PLAYING")
	ok(await _wait(func() -> bool: return sim.tick > frozen and sim.x > frozen_x), "the flight carries on")

	# back button: pause, then resume
	App.handle_back()
	eq(App.state, "PAUSED", "back pauses during play")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.state == "PLAYING"), "back again resumes")

	# backgrounding the app pauses and saves a checkpoint
	App.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	eq(App.state, "PAUSED", "app-pause notification pauses the flight")
	frozen_x = sim.x
	await frames(30)
	eq(sim.x, frozen_x, "the plane waits while the app is in the background")
	ok(Progress.has_resumable_session(Save.data), "and the flight is saved, in case the app is closed now")
	eq(int(Save.data["session"]["stamps"]), sim.stamps, "with the stamps collected so far")
	App.resume()
	await _wait(func() -> bool: return App.state == "PLAYING")

	# game over: exactly one trip to the result screen; stamps banked exactly once
	App.current.set("autoplay", false)
	sim.set_hold(false)
	ok(await _wait(func() -> bool: return sim.dead, 3600), "hands off in a real flight ends it")
	eq(sim.bounces_used + sim.bounces_left, 2, "the assist bounce was either spent on exactly one soft bump or was still in hand for a head-on hit (%d bumps in all, one of them in practice)" % sim.bounces_used)
	var collected := sim.stamps
	var flown := sim.meters
	ok(await _wait(func() -> bool: return App.screen_name == "results" and not App.transitioning, 600), "the result screen appears")
	eq(App.state, "RESULTS", "state is RESULTS")
	eq(App.state_log.count("PLAYING>RESULTS"), 1, "exactly one PLAYING>RESULTS transition")
	eq(int(Save.data["total_flights"]), 1, "the flight was banked once")
	var on_disk := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	on_disk.load_data()
	eq(int(on_disk.data["total_flights"]), 1, "and the finished flight is already in the save file on disk: closing the app on the result screen loses nothing")
	eq(int(Save.data["stamps"]), collected, "every stamp is in the album, exactly once")
	eq(int(Save.data["best_distance"]), flown, "and the distance is the best so far")
	ok(Progress.has_postcard(Save.data, "pc_first"), "the first postcard is on the shelf")
	no(bool(Save.data["session"]["active"]), "no session is left open after a finished flight")

	# retry: a new flight, no tutorial the second time
	App.go("game", {})
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "retry loads the game")
	var sim2: FlightSim = App.current.get("sim")
	ok(sim2 != sim, "retry creates a new simulation")
	eq(App.state, "PLAYING", "retry: straight into PLAYING")
	eq(sim2.form_id(), "glider", "retry: the plane is a glider again")
	eq(sim2.meters + sim2.score + sim2.stamps + sim2.folds, 0, "retry: counters at zero")
	no(sim2.practice, "retry: not practice")
	eq(sim2.bounces_left, 1, "retry: the warning bounce is back")
	ok(await _wait(func() -> bool: return sim2.tick > 5), "retry: the flight is live")
	eq(int(Save.data["stamps"]), collected, "the album is unchanged by the retry")

	# T05: restart clears the fold state (fold twice, restart from the pause menu while the cooldown runs)
	fold_at = (App.current.get("hud") as GameHud).fold_button().get_center()
	_touch(0, open_air, true)
	_touch(1, fold_at, true)
	_touch(1, fold_at, false)
	await frames(30)
	_touch(1, fold_at, true)
	_touch(1, fold_at, false)
	eq(sim2.form_id(), "stunt", "T05: two folds in, the plane is the stunt plane")
	gt(sim2.fold_cooldown, 0.0, "T05: the fold cooldown is running")
	lt(sim2.fold_progress, 1.0, "T05: and the paper is mid-fold")
	App.pause()
	App.current.call("restart")
	App.current.call("restart")
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning and App.current.get("sim") != sim2), "T05: restart loads a fresh flight")
	var sim3: FlightSim = App.current.get("sim")
	eq(sim3.form_id(), "glider", "T05: the new flight is a glider")
	eq(sim3.fold_cooldown, 0.0, "T05: no cooldown is carried over")
	eq(sim3.fold_progress, 1.0, "T05: the paper is settled")
	eq(sim3.folds, 0, "T05: no folds counted")
	no(sim3.holding, "T05: no finger is still held from the old flight")
	no(tree.paused, "T05: and the game is not left paused")
	await frames(3)
	var hud3: GameHud = App.current.get("hud")
	eq(hud3.form_id, "glider", "T05: the HUD shows the glider")
	eq(hud3.next_form, "dart", "T05: and the FOLD button offers the dart")
	eq(hud3.cooldown_k, 0.0, "T05: with no cooldown ring")
	eq(int(Save.data["total_flights"]), 2, "the flight that was restarted was banked, once")

	# leaving mid-flight keeps the flight; CONTINUE resumes it
	App.current.set("autoplay", true)
	ok(await _wait(func() -> bool: return sim3.max_segment >= 3 and sim3.stamps >= 2, 4200), "the new flight reaches its fourth piece")
	App.pause()
	App.current.call("leave_to_home")
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "leaving from pause reaches home")
	eq(App.state, "HOME", "state is HOME")
	no(tree.paused, "the tree is unpaused after leaving")
	eq(App.modal_count(), 0, "no dialog is left open")
	eq(Engine.time_scale, 1.0, "time scale is normal")
	ok(Progress.has_resumable_session(Save.data), "the flight is waiting to be continued")
	var saved_stamps := int(Save.data["session"]["stamps"])
	var saved_segment := int(Save.data["session"]["segment"])
	eq(int(Save.data["total_flights"]), 2, "and has not been banked")
	App.go("game", {"resume": true})
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "CONTINUE loads the game")
	var sim4: FlightSim = App.current.get("sim")
	eq(sim4.max_segment, saved_segment, "resumed in the piece the flight had reached")
	eq(sim4.stamps, saved_stamps, "with its stamps")
	eq(sim4.form_id(), "glider", "thrown again as the glider")
	eq(App.state, "PLAYING", "and playing")
	App.pause()
	App.current.call("leave_to_home")
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "home again")

	# the workshop and the postcard shelf open and return
	App.go("workshop")
	ok(await _wait(func() -> bool: return App.screen_name == "workshop" and not App.transitioning), "the workshop opens")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "back from the workshop returns home")
	App.go("shelf")
	ok(await _wait(func() -> bool: return App.screen_name == "shelf" and not App.transitioning), "the postcard shelf opens")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "back from the shelf returns home")

	App.reset_for_tests()
	Save.store.delete_files()
