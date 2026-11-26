extends Bot
## End-to-end play-test: drives the real game with real touch events through
## every screen and captures screenshots as evidence.
##   tools/run_bot.sh bot_smoke.gd /tmp/shots 390x844
##
## The first flight is flown with real multi-touch input: one finger holds and
## lets go anywhere on the screen (climb / sink), another taps the FOLD button.
## The decisions come from the reference pilot's decide(); only the delivery is
## different from autoplay.

const HOLD_FINGER := 0
const FOLD_FINGER := 1

var _open_air: Vector2 = Vector2.ZERO
var _holding: bool = false
var _pilot: FlightAutopilot


func _game() -> Node:
	return App.current


func _sim() -> FlightSim:
	return App.current.get("sim")


func _view() -> CourseView:
	return App.current.get("view")


func _hud() -> GameHud:
	return App.current.get("hud")


func _fold_point() -> Vector2:
	return _hud().fold_button().get_center()


## One real tap on the FOLD button.
func _tap_fold() -> void:
	var at := _fold_point()
	touch_down(at, FOLD_FINGER)
	await wait_frames(2)
	touch_up(at, FOLD_FINGER)
	await wait_frames(1)


## Delivers one tick of the reference pilot's decision through touches.
func _touch_drive(folds: bool) -> void:
	_pilot.decide()
	if _pilot.want_hold and not _holding:
		touch_down(_open_air, HOLD_FINGER)
		_holding = true
	elif not _pilot.want_hold and _holding:
		touch_up(_open_air, HOLD_FINGER)
		_holding = false
	if folds and _pilot.want_fold:
		var at := _fold_point()
		touch_down(at, FOLD_FINGER)
		touch_up(at, FOLD_FINGER)


func _release_all() -> void:
	if _holding:
		touch_up(_open_air, HOLD_FINGER)
		_holding = false


## Flies with real touches until `done` is true (or the timeout passes).
func _fly_until(done: Callable, timeout: float = 30.0, folds: bool = false) -> bool:
	var sim := _sim()
	_pilot = FlightAutopilot.new(sim)
	for i in int(timeout * 60.0):
		if done.call() or sim.dead:
			break
		_touch_drive(folds)
		await wait_frames(1)
	_release_all()
	await wait_frames(2)
	return done.call()


func _colour_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _nearest(img: Image, at: Vector2, target: Color) -> float:
	var best := 9.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			best = minf(best, _colour_distance(img.get_pixel(clampi(int(at.x) + dx, 0, img.get_width() - 1), clampi(int(at.y) + dy, 0, img.get_height() - 1)), target))
	return best


## True when a gate is fully on screen ahead of the plane.
func _gate_in_view() -> bool:
	var view := _view()
	var sim := _sim()
	var vp := App.viewport_size()
	for seg in sim.course.window(sim.segment_index(), sim.segment_index() + 1):
		for g in seg["gates"]:
			var x0 := view.world_to_screen(Vector2(float(g["x0"]), 0.0)).x
			var x1 := view.world_to_screen(Vector2(float(g["x1"]), 0.0)).x
			if x0 > vp.x * view.plane_at + 70.0 and x1 < vp.x - 14.0:
				return true
	return false


## G1/G2 evidence: what is drawn is where the rules say it is. The ink outline of
## every stack and hanger on screen lies exactly on the edges of its collision
## rectangle (ink just inside the edge, none just outside), and the plane's paper
## is at its simulated position.
func _check_drawing_matches_rules(label: String) -> void:
	var game := _game()
	var sim := _sim()
	var view := _view()
	var hud := _hud()
	game.set_process(false)
	await wait_frames(80)  # let pop-ups and particles fade
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform()
	var vp := App.viewport_size()
	var ink := PaperArt.INK
	var height := float(sim.t["world_height"])
	var plane_on := view.world_to_screen(view.draw_at)
	var checked := 0
	var wrong: PackedStringArray = []
	var left := view.left_x()
	var right := left + vp.x / view.unit
	for seg in sim.course.window(sim.course.index_at(left), sim.course.index_at(right)):
		for o in seg["obstacles"]:
			if str(o["kind"]) == "floater":
				continue
			var rect: Rect2 = o["rect"]
			if rect.position.x < left + 12.0 or rect.end.x > right - 12.0:
				continue  # not fully on screen
			var mid := clampf(rect.get_center().y, 40.0, height - 40.0)
			var free_end := rect.end.y if str(o["kind"]) == "stack" else rect.position.y
			var away := 1.0 if str(o["kind"]) == "stack" else -1.0
			# [a point on the outline, a point just outside it]
			var probes := [
				[Vector2(rect.position.x + 1.3, mid), Vector2(rect.position.x - 6.0, mid)],
				[Vector2(rect.end.x - 1.3, mid), Vector2(rect.end.x + 6.0, mid)],
				[Vector2(rect.get_center().x, free_end - away * 1.3), Vector2(rect.get_center().x, free_end + away * 6.0)],
			]
			for probe in probes:
				var on: Vector2 = view.world_to_screen(probe[0])
				var off: Vector2 = view.world_to_screen(probe[1])
				if on.y < view.ceiling_y + 4.0 or on.y > view.floor_y - 4.0 or off.y < view.ceiling_y + 4.0 or off.y > view.floor_y - 4.0:
					continue
				if on.distance_to(plane_on) < 60.0 or off.distance_to(plane_on) < 60.0:
					continue
				var near_stamp := false
				for s in seg["stamps"]:
					if (s["pos"] as Vector2).distance_to(probe[1]) < 34.0:
						near_stamp = true
				if near_stamp:
					continue
				checked += 1
				var d_on := _nearest(img, xf * on, ink)
				var d_off := _colour_distance(img.get_pixelv(Vector2i(xf * off)), ink)
				if d_on > 0.14 or d_off < 0.2:
					wrong.append("%s %s at %s: edge %.2f, outside %.2f" % [seg["id"], o["kind"], str(Vector2i(probe[0])), d_on, d_off])
	# the plane: its paper (top side, underside or stripe) somewhere in the middle of its box.
	# The box of the dart is only a few pixels tall, so look in a small neighbourhood rather than at one pixel.
	var half := sim.half_size()
	var plane_ok := sim.invulnerable > 0.0
	for colour_key in ["top", "under", "mark"]:
		var colour := Color(str(view.paper.get(colour_key, "F9F5E9")))
		for dy in range(-3, 4):
			for dx in range(-4, 5):
				var at := Vector2i(xf * plane_on) + Vector2i(dx, dy)
				if _colour_distance(img.get_pixel(clampi(at.x, 0, img.get_width() - 1), clampi(at.y, 0, img.get_height() - 1)), colour) < 0.08:
					plane_ok = true
	game.set_process(true)
	expect(hud != null and checked >= 3 and wrong.is_empty(), "%s: every obstacle edge on screen is drawn where the rules have it (%d points checked%s)" % [label, checked, "" if wrong.is_empty() else "; off: " + "; ".join(wrong)])
	expect(plane_ok, "%s: the plane is drawn at its simulated position (%d x %d px box)" % [label, int(half.x * 2.0), int(half.y * 2.0)])


## True when nothing stands in the next `px` of the course.
func _clear_ahead(sim: FlightSim, px: float) -> bool:
	for seg in sim.course.window(sim.segment_index(), sim.segment_index() + 1):
		for o in seg["obstacles"]:
			var rect: Rect2 = o["rect"]
			if rect.end.x > sim.x - 30.0 and rect.position.x < sim.x + px:
				return false
	return true


## The controls never cover the flight, and are big enough for a thumb.
func _check_controls(label: String) -> void:
	var hud := _hud()
	var view := _view()
	var vp := App.viewport_size()
	var fold := hud.fold_button()
	expect(fold.size.x >= 80.0 and fold.size.y >= 80.0, "%s: the FOLD button is %d px wide" % [label, int(fold.size.x)])
	expect(fold.position.x >= 0.0 and fold.end.x <= vp.x and fold.end.y <= vp.y, "%s: the FOLD button is fully on screen" % label)
	expect(fold.position.y >= view.floor_y - 1.0, "%s: the FOLD button sits below the corridor, not over the flight" % label)
	for node_name in ["PauseButton", "DistancePill", "StampBadge", "FormBadge"]:
		var c := find(node_name)
		expect(c != null and c.get_global_rect().end.y <= view.ceiling_y + 1.0, "%s: %s sits above the corridor" % [label, node_name])
	expect(view.ceiling_y > 0.0 and view.floor_y < vp.y and view.floor_y - view.ceiling_y > vp.y * 0.5, "%s: the whole corridor is on screen and uses most of it (%d px of %d)" % [label, int(view.floor_y - view.ceiling_y), int(vp.y)])


func run() -> void:
	var vp := App.viewport_size()
	_open_air = Vector2(vp.x * 0.3, vp.y * 0.55)

	await wait_state("HOME")
	if App.args.has("large-text"):  # accessibility pass: run the whole scenario with larger text
		Save.set_setting("large_text", true)
		UI.text_scale = 1.15
		App.go("home")
		await wait(0.5)
	step("home screen")
	await wait_state("HOME")
	await wait(0.6)
	audit_layout()
	expect(find("PlayButton") != null, "home shows a PLAY button")
	expect(find("NewRunButton") == null, "no 'New flight' on a fresh save")
	await shot("home")

	step("settings from home")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.4)
	audit_layout()
	await shot("settings")
	await tap_node("ReducedMotionToggle")
	expect(bool(Save.setting("reduced_motion")), "reduce-motion toggle switches on")
	await tap_node("ReducedMotionToggle")
	expect(not bool(Save.setting("reduced_motion")), "and off again")
	expect(find("FlightAssistToggle") != null and find("LeftHandedToggle") != null, "settings offer the flight-assist and left-handed toggles")
	var slider := await wait_for("SfxSlider")
	if slider != null:
		var r := slider.get_global_rect()
		await drag(Vector2(r.position.x + r.size.x * 0.9, r.get_center().y), Vector2(r.position.x + r.size.x * 0.3, r.get_center().y), 0.2)
		expect(float(Save.setting("sfx")) < 0.6, "dragging the SFX slider lowers the volume (now %.2f)" % float(Save.setting("sfx")))
	await tap_node("DoneButton")
	await wait(0.3)
	expect(App.modal_count() == 0, "settings closed")

	step("first flight: onboarding card")
	await tap_node("PlayButton")
	await wait_screen("game")
	expect(App.state == "TUTORIAL", "first flight starts in TUTORIAL state")
	await wait_for("IntroModal")
	await wait(0.3)
	audit_layout()
	await shot("onboarding")
	var sim := _sim()
	var frozen := sim.tick
	await wait(0.3)
	expect(sim.tick == frozen, "the flight waits while the onboarding card is open")
	await tap_node("GoButton")
	await wait(0.3)
	var hud := _hud()
	_check_controls("first flight")

	step("practice: hold climbs, letting go sinks (T03, real touches)")
	var start_alt := sim.alt
	await wait_frames(20)
	expect(sim.alt == start_alt and sim.form_id() == "glider", "the throw carries the glider level before the first touch")
	await shot("practice_start")
	touch_down(_open_air, HOLD_FINGER)
	await wait_frames(25)
	expect(sim.holding and sim.alt > start_alt + 10.0, "a finger held anywhere climbs (%.0f -> %.0f)" % [start_alt, sim.alt])
	touch_up(_open_air, HOLD_FINGER)
	expect(await wait_until(func() -> bool: return sim.va < 0.0, 1.5), "letting go sinks")
	expect(not sim.holding, "and the hold is released")

	step("practice: a bump is forgiven, the flight goes on")
	expect(await wait_until(func() -> bool: return sim.bounces_used >= 1, 12.0), "hands off, the plane comes down and bumps")
	expect(not sim.dead and App.state == "TUTORIAL", "no game over while learning")
	await wait_frames(10)
	await shot("practice_bump")

	step("practice: fly the coached pieces with touches (T03)")
	expect(await _fly_until(func() -> bool: return sim.segment_index() >= 1, 20.0), "touch-flown past the first gate")
	var bumps := sim.bounces_used
	await wait_frames(3)
	expect(hud.advice_form == "dart" and hud.advice_taps == 1, "the FOLD button suggests the dart for the slot (%s x%d)" % [hud.advice_form, hud.advice_taps])
	await shot("practice_fold_tip")
	await _tap_fold()
	expect(sim.form_id() == "dart" and sim.folds == 1, "a tap on FOLD folds the glider into the dart")
	await wait_frames(3)
	expect(hud.form_id == "dart" and hud.advice_form.is_empty(), "the HUD shows the dart and the tip is gone")
	expect(await _fly_until(func() -> bool: return sim.segment_index() >= 2, 20.0), "the dart is touch-flown through the slot")
	await wait_frames(3)
	expect(hud.advice_form == "stunt", "the FOLD button suggests the stunt plane for the slalom")

	step("practice: a double tap folds once (T02, real touches)")
	var at := _fold_point()
	touch_down(at, FOLD_FINGER)
	touch_up(at, FOLD_FINGER)
	await wait_frames(2)
	touch_down(at, FOLD_FINGER)
	touch_up(at, FOLD_FINGER)
	await wait_frames(2)
	expect(sim.form_id() == "stunt" and sim.folds == 2, "two quick taps on FOLD fold once: the second falls in the cooldown (%s, %d folds)" % [sim.form_id(), sim.folds])
	expect(hud.cooldown_k > 0.0, "and the FOLD button shows its cooldown ring")
	await shot("practice_cooldown")
	expect(await _fly_until(func() -> bool: return App.state == "PLAYING", 30.0), "the stunt plane is touch-flown through the slalom, and the tutorial ends")
	expect(sim.bounces_used == bumps, "touch-flown through the slot and the slalom without a single bump")
	expect(bool(Save.data["tutorial_complete"]), "tutorial completion is saved")
	expect(not sim.practice and sim.bounces_left == 1, "bumps count from here, with one warning bounce in hand")
	await shot("practice_done")

	step("auto-pilot takes over for a longer flight")
	_game().set("autoplay", true)
	expect(await wait_until(func() -> bool: return sim.max_segment >= 5 or sim.dead, 60.0), "auto-pilot reaches the sixth piece")
	await wait_until(func() -> bool: return _gate_in_view() or sim.dead, 40.0)
	await shot("gameplay_1")
	await _check_drawing_matches_rules("first check")
	expect(await wait_until(func() -> bool: return (sim.max_segment >= 9 and sim.stamps >= 30) or sim.dead, 120.0), "auto-pilot reaches the tenth piece with 30 stamps")
	await wait_until(func() -> bool: return _gate_in_view() or sim.dead, 40.0)
	await shot("gameplay_2")
	await _check_drawing_matches_rules("second check")
	_check_controls("mid-flight")
	expect(not sim.dead, "auto-pilot is still flying")
	expect(sim.meters >= 300 and sim.score > sim.meters, "distance, stamps and tricks are adding up (%d m, %d stamps, score %d)" % [sim.meters, sim.stamps, sim.score])

	step("pause freezes the flight; resume continues")
	await tap_node("PauseButton")
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "pause button pauses")
	var frozen_tick := sim.tick
	var frozen_x := sim.x
	await wait(1.5)
	expect(sim.tick == frozen_tick and sim.x == frozen_x, "the plane does not move while the pause menu is open")
	audit_layout()
	await shot("paused")

	step("settings from the pause menu: the FOLD button can move to the left")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.3)
	await tap_node("LeftHandedToggle")
	expect(bool(Save.setting("left_handed")), "left-handed toggle switches on")
	await tap_node("DoneButton")
	await wait(0.3)
	await tap_node("ResumeButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "resume returns to PLAYING")
	await wait(0.5)
	expect(sim.tick > frozen_tick and sim.x > frozen_x, "the flight runs again after resume")
	expect(hud.fold_button().get_center().x < vp.x * 0.5, "the FOLD button is now on the left")
	_check_controls("left-handed")
	await shot("left_handed")
	Save.set_setting("left_handed", false)
	hud.set_layout(false, Progress.equipped_item(Save.data, "paper"))

	step("back button pauses and resumes")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "back pauses during play")
	frozen_x = sim.x
	await wait(0.5)
	expect(sim.x == frozen_x, "the plane waits there as well")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "back again resumes")

	step("app sent to background auto-pauses")
	App.notification(NOTIFICATION_APPLICATION_PAUSED)
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "backgrounding the app pauses the flight")
	expect(Save.flush(), "save is flushed on background")

	step("save & go home keeps the flight resumable")
	var stamps := sim.stamps
	var piece := sim.max_segment
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.4)
	expect(find("NewRunButton") != null, "home offers CONTINUE FLIGHT + New flight")
	audit_layout()
	await shot("home_continue")
	await tap_node("PlayButton")
	await wait_screen("game")
	sim = _sim()
	hud = _hud()
	expect(sim.max_segment == piece and sim.stamps == stamps, "resumed in the same piece with the same %d stamps" % stamps)
	expect(App.state == "PLAYING" and sim.form_id() == "glider", "resumed straight into PLAYING, thrown again as the glider")
	await wait(0.4)
	await shot("resumed")

	step("hands off: one warning bump, then the flight ends -> results")
	var folds_before := sim.folds
	await _tap_fold()
	await wait(0.5)
	await _tap_fold()
	expect(sim.folds == folds_before + 2 and sim.form_id() == "stunt", "folded twice with real taps (now the %s)" % sim.form_id())
	# let the pilot fly on to a clear stretch, so the first thing the plane touches is the floor
	_game().set("autoplay", true)
	expect(await wait_until(func() -> bool: return _clear_ahead(sim, 520.0) or sim.dead, 40.0), "a clear stretch of floor comes up")
	_game().set("autoplay", false)
	await wait_frames(2)
	if sim.form_id() == "glider":
		await _tap_fold()
	expect(not sim.holding and sim.form_id() != "glider", "hands off, flying as the %s" % sim.form_id())
	var used := sim.bounces_used
	expect(await wait_until(func() -> bool: return sim.bounces_used > used or sim.dead, 20.0), "hands off, the plane comes down")
	expect(not sim.dead and sim.bounces_left == 0, "touching the floor is forgiven once: that was the warning bounce")
	await wait_frames(12)
	await shot("warning_bump")
	expect(await wait_until(func() -> bool: return sim.dead, 20.0), "the next touch ends the flight")
	expect(sim.game_overs == 1 and sim.death_reason == "ground", "exactly one game over, on the floor (%s)" % sim.death_reason)
	stamps = sim.stamps
	var meters := sim.meters
	await wait_frames(20)
	await shot("crash")
	await wait_screen("results", 8.0)
	await wait(0.6)
	expect(App.state == "RESULTS", "state is RESULTS")
	audit_layout()
	expect(find("ReasonLabel") != null, "results explain why the flight ended")
	var shown := find("DistanceValue") as Label
	expect(shown != null and shown.text == "%d m" % meters, "results show the distance flown (%s)" % (shown.text if shown != null else "?"))
	expect(int(Save.data["stamps"]) == stamps, "every stamp reached the album exactly once (%d)" % stamps)
	expect(int(Save.data["best_distance"]) == meters and find("NewBestBadge") != null, "the distance is the new best")
	expect(find("RewardRow") != null, "the stamps banked are shown")
	expect((find("PostcardRow") != null) == (not (Save.data["postcards"] as Array).is_empty()), "postcards earned are shown")
	await shot("results")

	step("retry clears the fold state (T05)")
	await tap_node("RetryButton")
	await wait_screen("game")
	sim = _sim()
	hud = _hud()
	expect(sim.form_id() == "glider" and sim.folds == 0 and sim.fold_cooldown == 0.0 and sim.fold_progress == 1.0, "retry starts as a settled glider with no cooldown")
	expect(sim.meters <= 2 and sim.stamps == 0 and sim.score <= 2 and not sim.dead, "counters start again from zero (%d m, %d stamps)" % [sim.meters, sim.stamps])
	await wait_frames(4)
	expect(hud.form_id == "glider" and hud.next_form == "dart" and hud.cooldown_k == 0.0, "the HUD shows the glider and offers the dart")
	expect(App.state == "PLAYING", "no tutorial the second time")
	expect(int(Save.data["stamps"]) == stamps, "the album still holds the same stamps (nothing banked twice)")

	step("pause menu: starting a new flight asks first, then really restarts")
	_game().set("autoplay", true)
	await wait_until(func() -> bool: return sim.stamps >= 3 or sim.dead, 30.0)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await wait(0.3)
	audit_layout()
	await shot("confirm_new_flight")
	await tap_node("NoButton")
	await wait(0.3)
	expect(App.state == "PAUSED" and _sim() == sim, "'Keep flying' leaves the flight untouched")
	var in_hand := sim.stamps
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await tap_node("YesButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING" and _sim() != sim and not App.transitioning, 4.0), "confirming starts a fresh flight")
	sim = _sim()
	expect(sim.meters <= 2 and sim.stamps == 0 and sim.form_id() == "glider", "the new flight starts from the throw, as the glider")
	expect(int(Save.data["stamps"]) == stamps + in_hand, "the stamps from the abandoned flight still reached the album")
	await wait(0.4)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseHomeButton")
	await wait_screen("home")

	step("workshop: stamps buy a trail; what cannot be afforded stays locked")
	var wallet := int(Save.data["stamps"])
	await tap_node("WorkshopButton")
	await wait_screen("workshop")
	await wait(0.5)
	audit_layout()
	var wallet_label := find("WalletLabel") as Label
	expect(wallet_label != null and wallet_label.text == str(wallet), "the workshop shows the real number of stamps (%s)" % (wallet_label.text if wallet_label != null else "?"))
	await shot("workshop")
	expect(wallet >= 25, "enough stamps for the dotted trail (%d)" % wallet)
	await _scroll_to("Action_trail_dots")
	await tap_node("Action_trail_dots")
	await wait_for("ConfirmModal")
	await tap_node("YesButton")
	await wait(0.6)
	expect(Progress.owns(Save.data, "trail_dots") and str(Save.data["equipped"]["trail"]) == "trail_dots", "the dotted trail is bought and in use")
	expect(int(Save.data["stamps"]) == wallet - 25, "and 25 stamps were spent, once")
	wallet_label = find("WalletLabel") as Label
	expect(wallet_label != null and wallet_label.text == str(wallet - 25), "the wallet shows what is left")
	await shot("workshop_bought")
	if int(Save.data["stamps"]) < 90:
		await _scroll_to("Action_dest_city")
		await tap_node("Action_dest_city")
		await wait(0.4)
		expect(not Progress.owns(Save.data, "dest_city"), "a destination that cannot be afforded stays locked")
	await _scroll_to("Action_paper_plain")
	App.handle_back()
	await wait_screen("home")

	step("postcard shelf shows what was really earned")
	await tap_node("ShelfButton")
	await wait_screen("shelf")
	await wait(0.5)
	audit_layout()
	var count := find("ShelfCount") as Label
	var have := (Save.data["postcards"] as Array).size()
	expect(count != null and count.text == "%d/%d" % [have, GameData.postcards().size()], "the shelf counts the real postcards (%s)" % (count.text if count != null else "?"))
	expect(have >= 1 and find("Card_pc_first") != null, "Maiden Flight is on the shelf")
	await shot("shelf")
	App.handle_back()
	await wait_screen("home")
	await wait(0.3)
	await shot("home_end")


func _scroll_to(node_name: String) -> void:
	var target := await wait_for(node_name)
	if target == null:
		return
	var p := target.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p != null:
		(p as ScrollContainer).ensure_control_visible(target)
		await wait(0.3)
