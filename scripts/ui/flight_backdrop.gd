class_name FlightBackdrop
extends Control
## A live, non-interactive flight behind the menus: the reference pilot flying
## the course. Dimmed so menu text stays readable; frozen when reduce motion is on.

var _paper: Dictionary
var _trail: Dictionary
var _motif: String = "living"
var _dim: float = 0.5
var _seed: int = 5
var _sim: FlightSim
var _bot: FlightAutopilot
var _view: CourseView
var _veil: Control
var _clock: SimClock = SimClock.new()
var _prev: Vector2 = Vector2.ZERO


func _init(paper: Dictionary = {}, trail: Dictionary = {}, motif: String = "living", dim: float = 0.5) -> void:
	_paper = paper
	_trail = trail
	_motif = motif
	_dim = dim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	_view = CourseView.new()
	add_child(_view)
	_veil = Control.new()
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.draw.connect(_draw_veil)
	add_child(_veil)
	resized.connect(_on_resized)
	_restart()
	_on_resized()


func set_look(paper: Dictionary, trail: Dictionary, motif: String) -> void:
	_paper = paper
	_trail = trail
	_motif = motif
	_restart()
	_on_resized()


func _restart() -> void:
	GameData.ensure_loaded()
	_sim = FlightSim.new(GameData.tuning, GameData.make_course(_seed, false, _motif), 0)
	_sim.practice = true
	_bot = FlightAutopilot.new(_sim)
	_bot.collect = true
	# start a little way in, so there is something to see at once
	for i in 420:
		_bot.act()
		_sim.step()
	_sim.events.clear()
	_prev = Vector2(_sim.x, _sim.alt)
	_clock.reset()
	if _view != null:
		_view.setup(_sim, _paper, _trail)
		_view.update_view(0.0, 1.0, _prev)


func _on_resized() -> void:
	if _view == null:
		return
	_view.set_view_size(size if size.x > 0.0 else App.viewport_size(), 60.0, 60.0)
	_view.update_view(0.0, 1.0, _prev)
	_veil.queue_redraw()


func _process(delta: float) -> void:
	if _sim == null or App.reduced_motion():
		return
	for i in _clock.advance(delta):
		_bot.act()
		_prev = Vector2(_sim.x, _sim.alt)
		_sim.step()
		_sim.events.clear()
		if _sim.dead or _sim.max_segment > 40:
			_seed = 1 + (_seed % 40)
			_restart()
			return
	_view.update_view(delta, _clock.alpha(), _prev)


func _draw_veil() -> void:
	var r := Rect2(Vector2.ZERO, size)
	Draw.v_gradient(_veil, r, [Draw.alpha(Pal.INK, minf(1.0, _dim + 0.4)), Draw.alpha(Pal.INK, minf(1.0, _dim + 0.3)),
		Draw.alpha(Pal.INK, _dim * 0.55), Draw.alpha(Pal.INK, _dim * 0.8), Draw.alpha(Pal.INK, minf(1.0, _dim + 0.4))])
