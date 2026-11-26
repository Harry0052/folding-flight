extends Screen
## The flight itself: owns the RunSession, turns touches (and keys) into hold /
## fold, steps the simulation at a fixed 60 Hz and turns its events into sound,
## particles and HUD feedback. No game rules live here.
##
## Touch: hold anywhere to climb, let go to sink; the FOLD button cycles the
## three folds. Two thumbs work together (hold with one, fold with the other).
## Keyboard: space / up / W to climb, F / right / enter to fold.

const REASON_TEXT := {"ground": "TOUCHDOWN", "stack": "CRASH!", "hanger": "CRASH!", "floater": "BUMPED!"}
const TRICK_TEXT := {"close_shave": "CLOSE SHAVE", "thread": "THREADED!", "skim": "FLOOR SKIM", "soar": "SOARING"}
const FORM_TIP := {"dart": "slim and fast", "glider": "rides rising air", "stunt": "turns in a blink"}

var session: RunSession
var sim: FlightSim
var view: CourseView
var hud: GameHud
var coach: Coach
var clock: SimClock = SimClock.new()
## When true the reference pilot flies (demo / play-test bot).
var autoplay: bool = false

var _bot: FlightAutopilot
var _prev: Vector2 = Vector2.ZERO
var _hold_touches: Dictionary = {}
var _fold_touches: Dictionary = {}
var _key_hold: bool = false
var _tutorial: bool = false
var _held_once: bool = false
var _over: bool = false
var _over_left: float = 0.0
var _started: bool = false
var _intro: KitModal
var _hint_text: String = ""
var _hint_left: float = 0.0
var _results_sent: bool = false
var _flash: ColorRect
var _stamp_run: int = 0
var _stamp_clock: float = 0.0
var _was_autoplay: bool = false


func _enter() -> void:
	GameData.ensure_loaded()
	var want_resume := bool(screen_args.get("resume", false)) and Progress.has_resumable_session(Save.data)
	_tutorial = not bool(Save.data["tutorial_complete"]) and not want_resume
	session = RunSession.resume(Save.data) if want_resume else RunSession.start_new(Save.data, _tutorial)
	sim = session.sim
	Save.commit()
	_bot = FlightAutopilot.new(sim)
	_bot.collect = true
	_prev = Vector2(sim.x, sim.alt)

	view = CourseView.new()
	view.name = "CourseView"
	add_child(view)

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Draw.alpha(Pal.PAPER, 0.0)
	add_child(_flash)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: App.pause())
	hud.set_layout(bool(Save.setting("left_handed", false)), Progress.equipped_item(Save.data, "paper"))
	coach = Coach.new()
	coach.name = "Coach"
	add_child(coach)
	view.setup(sim, Progress.equipped_item(Save.data, "paper"), Progress.equipped_item(Save.data, "trail"))
	get_viewport().size_changed.connect(_on_resized)
	App.paused_changed.connect(_on_paused_changed)
	_on_resized()
	hud.refresh(sim)

	Audio.play_music("theme")
	App.set_state("TUTORIAL" if _tutorial else "PLAYING")
	if _tutorial and not bool(screen_args.get("skip_intro", false)):
		_show_intro()
	else:
		_started = true
		if session.resumed:
			hud.banner("FLIGHT RESUMED", Pal.PAPER)


func _on_resized() -> void:
	if view == null:
		return
	view.set_view_size(size if size.x > 0.0 else App.viewport_size(), hud.top_reserved(), hud.bottom_reserved())
	view.update_view(0.0, 1.0, _prev)


func _on_paused_changed(paused: bool) -> void:
	if paused:
		_save_checkpoint()
	elif sim != null:
		# settings may have changed while paused
		hud.set_layout(bool(Save.setting("left_handed", false)), Progress.equipped_item(Save.data, "paper"))
		if not bool(Save.setting("flight_assist", true)):
			sim.bounces_left = 0
		if not sim.dead and not autoplay:
			sim.launch_left = maxf(sim.launch_left, 0.6)  # a moment of level flight to get a thumb back down
	_drop_touches()  # a finger lifted while the pause menu was open must not keep climbing


## The short onboarding card shown before the very first flight.
func _show_intro() -> void:
	_intro = KitModal.new("Your first flight", true, 340.0)
	_intro.name = "IntroModal"
	for line in [["hand", "HOLD anywhere to climb"], ["arrow_down", "Let go to sink"], ["retry", "Tap FOLD to change shape"]]:
		var row := UI.hbox(14)
		var ic := KitIcon.new(str(line[0]), Pal.PEACH, 30)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var text := UI.label(str(line[1]), 18, Pal.PAPER, true, HORIZONTAL_ALIGNMENT_LEFT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # wrap inside the card on narrow phones
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_intro.add(row)
	_intro.add_button("Throw it!", "primary", "go")
	App.push_modal(_intro)
	_intro.closed.connect(func(_r: String) -> void:
		_intro = null
		_started = true)
	var auto := create_tween()  # bound to this screen, so it cannot fire after the screen is gone
	auto.tween_interval(3.5)
	auto.tween_callback(func() -> void:
		if _intro != null and is_instance_valid(_intro):
			_intro.close("timeout"))


# ---- input -----------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not _started or _over or autoplay or sim == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if hud.fold_button().grow(14.0).has_point(touch.position):
				_fold_touches[touch.index] = true
				sim.fold()
			else:
				_hold_touches[touch.index] = true
				_held_once = true
		else:
			_hold_touches.erase(touch.index)
			_fold_touches.erase(touch.index)
		_sync_input()
	elif event is InputEventKey and not (event as InputEventKey).echo:
		var key := event as InputEventKey
		if key.pressed and key.physical_keycode in [KEY_F, KEY_RIGHT, KEY_ENTER, KEY_SHIFT]:
			sim.fold()
		_key_hold = Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W)
		if _key_hold:
			_held_once = true
		_sync_input()


func _sync_input() -> void:
	sim.set_hold(_key_hold or not _hold_touches.is_empty())
	hud.set_fold_down(not _fold_touches.is_empty())


func _drop_touches() -> void:
	_hold_touches.clear()
	_fold_touches.clear()
	_key_hold = false
	if sim != null and not autoplay:
		sim.set_hold(false)
	if hud != null:
		hud.set_fold_down(false)


func on_back() -> bool:
	return false  # default handling: dialogs close first, otherwise App pauses the flight


# ---- frame loop -------------------------------------------------------------------
func _process(delta: float) -> void:
	if sim == null:
		return
	_stamp_clock += delta
	if _over:
		_over_left -= delta
		view.update_view(delta, 1.0, Vector2(sim.x, sim.alt))
		if _over_left <= 0.0:
			_after_crash()
		return
	if _was_autoplay and not autoplay:
		_sync_input()  # the reference pilot let go of the controls: only real touches count again
	_was_autoplay = autoplay
	if _started:
		var steps := clock.advance(delta)
		for i in steps:
			if autoplay:
				_bot.act()
			_prev = Vector2(sim.x, sim.alt)
			sim.step()
			_drain_events()
			if sim.dead:
				break
		if steps > 0 and not sim.dead and session.maybe_checkpoint(Save.data):
			Save.commit()
	view.update_view(delta, clock.alpha() if _started else 1.0, _prev)
	hud.refresh(sim)
	_update_advice()
	_update_coach(delta)
	hud.set_tip_visible(not coach.is_showing())


func _drain_events() -> void:
	if sim.events.is_empty():
		return
	var events := sim.events.duplicate()
	sim.events.clear()
	for e in events:
		_on_event(e)


func _on_event(e: Dictionary) -> void:
	var at: Vector2 = e["pos"]
	var reduced := App.reduced_motion()
	match str(e["type"]):
		"fold":
			# the signature moment: the paper snaps into its new shape
			var to := str(e["to"])
			Audio.play("fold_" + to)
			App.haptic(14)
			view.fold_pop()
			if not reduced:
				view.fx.emit(view.fx_at(at), 6, [Pal.PAPER, Pal.PAPER_SHADE], 120.0, 0.35, 260.0, Burst.Shape.SQUARE, 3.5)
			hud.pop(view.world_to_screen(at) + Vector2(0, -34), str(GameData.form(to).get("name", to)).to_upper(), Pal.PAPER, 18.0)
		"fold_denied":
			Audio.play("deny", -8.0)
			hud.deny()
		"stamp":
			_stamp_run = _stamp_run + 1 if _stamp_clock < 1.2 else 0
			_stamp_clock = 0.0
			Audio.play("stamp", -4.0, 1.0 + 0.06 * float(mini(_stamp_run, 8)))
			view.fx.sparkle(view.fx_at(e["at"]), Pal.PEACH, 6)
		"trick":
			var kind := str(e["kind"])
			var combo := int(e["combo"])
			Audio.play("trick", -3.0, 1.0 + 0.08 * float(combo - 1))
			App.haptic(18)
			var label := "%s +%d" % [str(TRICK_TEXT.get(kind, "TRICK")), int(e["points"])]
			if combo >= 2:
				label += "  x%d" % combo
			hud.pop(view.world_to_screen(at) + Vector2(30, -44), label, Pal.PEACH, 19.0)
			view.fx.emit(view.fx_at(at), 8, [Pal.PEACH, Pal.PAPER], 150.0, 0.5, 200.0, Burst.Shape.STAR, 4.0)
		"wind":
			Audio.play("wind_" + str(e["kind"]), -6.0)
			hud.pop(view.world_to_screen(at) + Vector2(60, 50), "HEADWIND" if str(e["kind"]) == "headwind" else "RISING AIR", Pal.PAPER, 17.0)
		"stall":
			Audio.play("stall")
			App.haptic(25)
		"bounce":
			Audio.play("bump")
			App.haptic(35)
			if not reduced:
				view.shake(6.0, 0.25)
				_flash_screen(Pal.PAPER, 0.3, 0.3)
			view.fx.dust(view.fx_at(at), Pal.PAPER, 8)
			if bool(e["free"]):
				hud.pop(view.world_to_screen(at) + Vector2(20, -40), "BUMP! No harm done", Pal.PAPER, 18.0)
			else:
				hud.banner("WARNING BUMP", Pal.PEACH)
				_show_hint("That was your one warning bump.", 3.0)
		"segment":
			_on_segment(e)
		"die":
			_on_crash(str(e["reason"]))


func _on_segment(e: Dictionary) -> void:
	if _tutorial and session.past_tutorial():
		_tutorial = false
		session.end_tutorial()
		Save.data["tutorial_complete"] = true
		App.set_state("PLAYING")
		Audio.play("tutorial_done")
		hud.banner("YOU CAN FLY!", Pal.MINT)
		_show_hint("Bumps count from here. Good luck!", 3.0)
		if not App.reduced_motion():
			view.fx.confetti(view.fx_at(Vector2(sim.x + 80.0, sim.alt + 40.0)), [Pal.PEACH, Pal.PAPER, Pal.BLUE_SOFT], 24)
	elif bool(e["new_motif"]):
		Audio.play("new_scene")
		hud.banner("OUT THE WINDOW!" if str(e["motif"]) == "city" else "BACK INDOORS", Pal.PAPER)
	if session.maybe_checkpoint(Save.data):
		Save.commit()


## The tip at the FOLD button: shown while the piece ahead suits another fold.
func _update_advice() -> void:
	if sim.dead or _over:
		hud.advise("", 0)
		return
	var seg := sim.course.segment(sim.segment_index())
	var want := str(seg["form"])
	var bands: Array = seg["bands"]
	var past := bands.is_empty() or sim.x - sim.half_size().x > float(bands[bands.size() - 1]["x1"])
	if not bool(seg["hint"]) or want.is_empty() or want == sim.form_id() or past:
		hud.advise("", 0)
		return
	var order: Array = sim.t["form_order"]
	var taps := posmod(order.find(want) - sim.form_i, order.size())
	hud.advise(want, taps)


func _flash_screen(color: Color, alpha: float, secs: float) -> void:
	_flash.color = Draw.alpha(color, alpha)
	var tw := _flash.create_tween()
	tw.tween_property(_flash, "color:a", 0.0, secs)


func _save_checkpoint() -> void:
	if session != null and not session.is_finished() and not sim.dead and not _tutorial:
		Progress.checkpoint(Save.data, session.run_id, sim.checkpoint())
		Save.commit()


func _on_crash(reason: String) -> void:
	_drop_touches()
	Engine.time_scale = 1.0
	Audio.play("crash")
	App.haptic(60)
	coach.hide_hint()
	hud.advise("", 0)
	hud.banner(str(REASON_TEXT.get(reason, "FLIGHT OVER")), Pal.DANGER)
	view.fx.emit(view.fx_at(Vector2(sim.x, sim.alt)), 14, [Pal.PAPER, Pal.PAPER_SHADE, Pal.PEACH], 220.0, 0.6, 500.0, Burst.Shape.SQUARE, 4.0)
	if not App.reduced_motion():
		view.shake(9.0, 0.35)
		_flash_screen(Pal.PAPER, 0.35, 0.4)
	_over = true
	_over_left = 1.1


func _after_crash() -> void:
	if _results_sent:
		return
	_results_sent = true
	var summary := session.summary()
	var banked := session.finish(Save.data)
	Save.flush()
	App.set_state("RESULTS")
	App.go("results", {"summary": summary, "banked": banked})


## Pause-menu actions (see main.gd for the menu itself).
func restart() -> void:
	if _results_sent:
		return
	_results_sent = true
	session.finish(Save.data)
	Save.flush()
	App.go("game", {})


func leave_to_home() -> void:
	_save_checkpoint()
	Save.flush()
	App.go("home")


# ---- tutorial / hints ----------------------------------------------------------------
func _show_hint(text: String, secs: float) -> void:
	_hint_text = text
	_hint_left = secs


func _update_coach(delta: float) -> void:
	# hints sit in the band below the corridor, beside the FOLD button, never over the flight
	var fold := hud.fold_button()
	var x0 := fold.end.x + 12.0 if hud.left_handed else 16.0
	var x1 := size.x - 16.0 if hud.left_handed else fold.position.x - 12.0
	coach.max_width = maxf(120.0, x1 - x0 - 36.0)
	coach.font_size = 16.0
	coach.margin_bottom = float(App.safe_margins().get("bottom", 0.0)) + 8.0
	var anchor := Vector2((x0 + x1) * 0.5, view.floor_y + 10.0 - 96.0)  # the bubble hangs 96 px below its anchor
	_hint_left = maxf(0.0, _hint_left - delta)
	if _hint_left > 0.0:
		coach.show_hint(_hint_text, anchor, "none", "below")
		return
	if _tutorial and _started and not sim.dead:
		var i := sim.segment_index()
		var form := sim.form_id()
		var text := ""
		if i == 0:
			text = "HOLD to climb. Let go to sink." if not _held_once else "Steer through the gap."
		elif i == 1:
			text = "Tap FOLD: the DART fits the slot." if form != "dart" else "Small taps keep it level."
		elif i == 2:
			text = "FOLD again: the STUNT plane turns fast." if form == "dart" else "Dive low, then climb high."
		if not text.is_empty():
			coach.show_hint(text, anchor, "none", "below")
			return
	coach.hide_hint()
