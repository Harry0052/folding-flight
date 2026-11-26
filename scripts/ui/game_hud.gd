class_name GameHud
extends Control
## In-flight HUD: distance and pause on top; stamps, combo, the current fold and
## any wind under them; and the FOLD button at the bottom (it only shows where
## to press - the game screen reads the touches). The button shows the fold a
## tap will give next, a ring while the fold cooldown runs, and a tip when the
## piece ahead suits another fold.

signal pause_pressed

const FOLD_SIZE := 92.0

var _distance: Label
var _stamps: Control
var _combo: Control
var _form: Control
var _pause: KitButton
var _float_host: Control
var _controls: Control

var stamps: int = 0
var combo: int = 0
var form_id: String = "glider"
var next_form: String = "dart"
var wind_kind: String = ""
var stalled: bool = false
var invulnerable: bool = false
var bounces_left: int = 0
var cooldown_k: float = 0.0
var fold_down: bool = false
var advice_form: String = ""
var advice_taps: int = 0
var paper: Dictionary = {}
var left_handed: bool = false
var show_tip: bool = true
var _clock: float = 0.0
var _deny: float = 0.0
var _last_m: int = -1
var _recent: Array[Dictionary] = []


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_controls = Control.new()
	_controls.name = "TouchControls"
	_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.draw.connect(_draw_controls)
	add_child(_controls)
	_float_host = Control.new()
	_float_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_float_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_float_host)

	var safe := UI.safe_area(12.0, 560.0)
	add_child(safe)
	var col := UI.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)
	var top := UI.hbox(8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	# the distance sits on its own dark pill so it reads over the ceiling and over the clouds alike
	var pill := UI.card(0.0, Draw.alpha(Pal.INK, 0.78), false)
	pill.name = "DistancePill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var psb := pill.get_theme_stylebox("panel") as StyleBoxFlat
	psb.set_corner_radius_all(24)
	psb.content_margin_left = 16
	psb.content_margin_right = 16
	psb.content_margin_top = 2
	psb.content_margin_bottom = 2
	_distance = UI.title("0 m", 30, Pal.PAPER)
	_distance.name = "DistanceLabel"
	_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pill.add_child(_distance)
	top.add_child(pill)
	top.add_child(UI.spacer(true))
	_pause = UI.icon_button("pause", 52.0, "secondary")
	_pause.name = "PauseButton"
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	top.add_child(_pause)

	var row := UI.hbox(6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_stamps = _chip("StampBadge", 58.0 + 16.0 * UI.text_scale, _draw_stamps)
	row.add_child(_stamps)
	_combo = _chip("ComboBadge", 44.0 * UI.text_scale, _draw_combo)
	row.add_child(_combo)
	row.add_child(UI.spacer(true))
	_form = _chip("FormBadge", 62.0 + 66.0 * UI.text_scale, _draw_form)
	row.add_child(_form)


func _chip(node_name: String, width: float, painter: Callable) -> Control:
	var c := Control.new()
	c.name = node_name
	c.custom_minimum_size = Vector2(width, 32)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(painter)
	return c


func _process(delta: float) -> void:
	_clock += delta
	_deny = maxf(0.0, _deny - delta * 4.0)
	if cooldown_k > 0.0 or _deny > 0.0 or stalled or not advice_form.is_empty():
		_controls.queue_redraw()


## Screen px the HUD needs above the corridor / below it.
func top_reserved() -> float:
	return float(App.safe_margins().get("top", 0.0)) + 12.0 + 52.0 + 4.0 + 32.0 + 10.0


func bottom_reserved() -> float:
	return float(App.safe_margins().get("bottom", 0.0)) + FOLD_SIZE + 20.0


func refresh(sim: FlightSim) -> void:
	if sim.meters != _last_m:
		_last_m = sim.meters
		_distance.text = "%d m" % sim.meters
	if stamps != sim.stamps:
		stamps = sim.stamps
		Fx.punch(_stamps, 0.2, 0.2)
		_stamps.queue_redraw()
	var shown_combo := sim.combo if sim.combo_left > 0.0 else 0
	if combo != shown_combo:
		combo = shown_combo
		if combo >= 2:
			Fx.punch(_combo, 0.25, 0.2)
		_combo.queue_redraw()
	var cd := clampf(sim.fold_cooldown / float(sim.t["fold_cooldown"]), 0.0, 1.0)
	var soft := sim.invulnerable > 0.0
	if form_id != sim.form_id() or wind_kind != sim.wind_kind or stalled != sim.stalled or soft != invulnerable or bounces_left != sim.bounces_left:
		if form_id != sim.form_id():
			Fx.punch(_form, 0.18, 0.2)
		form_id = sim.form_id()
		next_form = sim.next_form_id()
		wind_kind = sim.wind_kind
		stalled = sim.stalled
		invulnerable = soft
		bounces_left = sim.bounces_left
		_form.queue_redraw()
		_controls.queue_redraw()
	if not is_equal_approx(cd, cooldown_k):
		cooldown_k = cd
		_controls.queue_redraw()


## The fold a piece ahead suits (shown as a tip at the FOLD button); "" clears it.
func advise(form: String, taps: int) -> void:
	if form == advice_form and taps == advice_taps:
		return
	advice_form = form
	advice_taps = taps
	_controls.queue_redraw()


func set_fold_down(on: bool) -> void:
	if on != fold_down:
		fold_down = on
		_controls.queue_redraw()


## A press during the cooldown: the button shakes its head.
func deny() -> void:
	_deny = 1.0
	_controls.queue_redraw()


func set_layout(p_left_handed: bool, p_paper: Dictionary) -> void:
	left_handed = p_left_handed
	paper = p_paper
	if _controls != null:
		_controls.queue_redraw()
		_form.queue_redraw()


## Where the FOLD button is drawn (the game screen reads presses inside it).
func fold_button() -> Rect2:
	var m := App.safe_margins()
	var y := size.y - FOLD_SIZE - 12.0 - float(m.get("bottom", 0.0))
	if left_handed:
		return Rect2(16.0 + float(m.get("left", 0.0)), y, FOLD_SIZE, FOLD_SIZE)
	return Rect2(size.x - 16.0 - FOLD_SIZE - float(m.get("right", 0.0)), y, FOLD_SIZE, FOLD_SIZE)


func pop(screen_pos: Vector2, text: String, color: Color, size_px: float = 20.0) -> void:
	var sz := App.viewport_size()
	var now := Time.get_ticks_msec()
	var p := Vector2(clampf(screen_pos.x, 96.0, sz.x - 96.0), clampf(screen_pos.y, top_reserved() + 30.0, sz.y - bottom_reserved() - 20.0))
	_recent = _recent.filter(func(r: Dictionary) -> bool: return now - int(r["msec"]) < 700)
	var moved := true
	while moved:
		moved = false
		for r in _recent:
			var other: Vector2 = r["pos"]
			if absf(other.x - p.x) < 200.0 and absf(other.y - p.y) < 30.0:
				p.y = other.y - 30.0
				moved = true
	p.y = maxf(p.y, top_reserved() + 30.0)
	_recent.append({"pos": p, "msec": now})
	Fx.float_text(_float_host, p, text, color, size_px)


func banner(text: String, color: Color) -> void:
	var sz := App.viewport_size()
	Fx.float_text(_float_host, Vector2(sz.x * 0.5, top_reserved() + (sz.y - top_reserved() - bottom_reserved()) * 0.2), text, color, 28.0, 30.0)


func _draw_stamps() -> void:
	Draw.rounded_rect(_stamps, Rect2(Vector2.ZERO, Vector2(_stamps.size.x, 32)), Draw.alpha(Pal.INK, 0.78), 16.0)
	PaperArt.stamp(_stamps, Vector2(19, 16), 19.0, 0.1)
	if UI.font_bold != null:
		_stamps.draw_string(UI.font_bold, Vector2(36, 23), str(stamps), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(19), Pal.PAPER)


func _draw_combo() -> void:
	if combo < 2:
		return
	Draw.rounded_rect(_combo, Rect2(Vector2.ZERO, Vector2(_combo.size.x, 32)), Pal.PEACH, 16.0)
	if UI.font_bold != null:
		_combo.draw_string(UI.font_bold, Vector2(0, 23), "x%d" % combo, HORIZONTAL_ALIGNMENT_CENTER, _combo.size.x, UI.fs(19), Pal.INK)


## The current fold as a picture and a word, plus the wind the plane is in (symbol, not just colour).
func _draw_form() -> void:
	var w := _form.size.x
	var warn := stalled
	Draw.rounded_rect(_form, Rect2(Vector2.ZERO, Vector2(w, 32)), Pal.DANGER if warn else Draw.alpha(Pal.INK, 0.78), 16.0)
	PaperArt.form_icon(_form, Vector2(26, 16), 34.0, form_id, paper)
	if UI.font_bold != null:
		var text := "STALL" if warn else str(GameData.form(form_id).get("name", form_id)).to_upper()
		_form.draw_string(UI.font_bold, Vector2(50, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(15), Pal.PAPER)
	if not wind_kind.is_empty():
		PaperArt.wind_icon(_form, Vector2(w - 18.0, 16), 18.0, wind_kind, Pal.PEACH if wind_kind == "updraft" else Pal.BLUE_SOFT)


func _draw_controls() -> void:
	var c := _controls
	var r := fold_button()
	var centre := r.get_center()
	if _deny > 0.0 and not App.reduced_motion():
		centre.x += sin(_deny * 22.0) * 5.0 * _deny
	var radius := FOLD_SIZE * 0.5
	var wants := not advice_form.is_empty() or stalled
	c.draw_circle(centre, radius, Draw.alpha(Pal.INK, 0.72))
	c.draw_circle(centre, radius - 5.0, Pal.PEACH if fold_down else (Pal.BLUE if not wants else Pal.BLUE_DEEP))
	if wants:  # the tip: a ring that breathes, and a label above
		var pulse := 1.0 if App.reduced_motion() else 0.6 + 0.4 * absf(sin(_clock * 5.0))
		c.draw_arc(centre, radius - 2.5, 0.0, TAU, 48, Draw.alpha(Pal.DANGER if stalled else Pal.PEACH, pulse), 5.0, true)
	if cooldown_k > 0.0:  # the cooldown ring empties clockwise
		c.draw_arc(centre, radius - 2.5, -PI * 0.5, -PI * 0.5 + TAU * cooldown_k, 40, Pal.PAPER, 5.0, true)
	# the fold the next tap gives
	PaperArt.form_icon(c, centre + Vector2(0, -9.0), 46.0, next_form, paper, 0.55 if cooldown_k > 0.0 else 1.0)
	if UI.font_bold != null:
		c.draw_string(UI.font_bold, Vector2(centre.x - radius, centre.y + 30.0), "FOLD", HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, UI.fs(14), Pal.INK if fold_down else Pal.PAPER)
	if wants and show_tip and UI.font_bold != null:
		# the tip sits beside the button, inside the band below the corridor
		var name_up := str(GameData.form(advice_form if not stalled else "dart").get("name", "")).to_upper()
		var text := ("STALL! FOLD TO %s" % name_up) if stalled else ("FOLD%s FOR %s" % [" x2" if advice_taps >= 2 else "", name_up])
		var fs := UI.fs(14)
		var tw := UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var chip := tip_rect(tw + 22.0)
		Draw.rounded_rect(c, chip, Pal.DANGER if stalled else Pal.PEACH, 14.0)
		c.draw_string(UI.font_bold, Vector2(chip.position.x + 11.0, chip.position.y + 20.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Pal.PAPER if stalled else Pal.INK)


## Where the tip chip of the given width goes: beside the FOLD button, level with its middle.
func tip_rect(width: float) -> Rect2:
	var r := fold_button()
	var x := r.end.x + 8.0 if left_handed else r.position.x - 8.0 - width
	return Rect2(x, r.get_center().y - 14.0, width, 28.0)


## Hides the tip chip while a coach hint is using the same space.
func set_tip_visible(on: bool) -> void:
	if on != show_tip:
		show_tip = on
		_controls.queue_redraw()
