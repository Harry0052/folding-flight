class_name RunSession
extends RefCounted
## One flight from the throw (or a resume) to the banked result.

var sim: FlightSim
var course: CourseGen
var run_id: int = 0
var seed_value: int = 0
var dest: String = "dest_living"
var with_tutorial: bool = false
var resumed: bool = false
var banked: Dictionary = {}

var _finished: bool = false
var _saved_segment: int = 0


static func start_new(save: Dictionary, tutorial: bool = false) -> RunSession:
	GameData.ensure_loaded()
	Progress.bank_interrupted(save)
	var s := RunSession.new()
	s.run_id = Progress.begin_run(save, tutorial)
	var session: Dictionary = save["session"]
	s.seed_value = int(session["seed"])
	s.dest = str(session["dest"])
	s.with_tutorial = tutorial
	s.course = GameData.make_course(s.seed_value, tutorial, str(Progress.find_item(s.dest).get("motif", "living")))
	s.sim = FlightSim.new(GameData.tuning, s.course, 0)
	s.sim.practice = tutorial
	if bool((save["settings"] as Dictionary).get("flight_assist", true)):
		s.sim.bounces_left = int(GameData.tuning["assist_bounces"])
	return s


static func resume(save: Dictionary) -> RunSession:
	GameData.ensure_loaded()
	if not Progress.has_resumable_session(save):
		return start_new(save)
	var session: Dictionary = save["session"]
	var s := RunSession.new()
	s.resumed = true
	s.run_id = int(session["run_id"])
	s.seed_value = int(session["seed"])
	s.dest = str(session["dest"])
	s.course = GameData.make_course(s.seed_value, bool(session["lead"]), str(Progress.find_item(s.dest).get("motif", "living")))
	s.sim = FlightSim.new(GameData.tuning, s.course, int(session["segment"]))
	s.sim.apply_checkpoint(session)
	s._saved_segment = int(session["segment"])
	return s


## The first flight's coaching is over: bumps count from here on.
func end_tutorial() -> void:
	with_tutorial = false
	sim.practice = false


## True once the plane has flown past the tutorial pieces.
func past_tutorial() -> bool:
	return sim.max_segment >= course.tutorial_count()


## Saves a checkpoint when the plane has reached a new piece. Returns true if it did.
func maybe_checkpoint(save: Dictionary) -> bool:
	if _finished or sim.dead or with_tutorial or sim.max_segment == _saved_segment:
		return false
	_saved_segment = sim.max_segment
	Progress.checkpoint(save, run_id, sim.checkpoint())
	return true


func summary() -> Dictionary:
	return {"run_id": run_id, "score": sim.score, "meters": sim.meters, "stamps": sim.stamps, "folds": sim.folds,
		"tricks": sim.tricks, "trick_points": sim.trick_points, "best_combo": sim.best_combo, "dest": dest,
		"reason": sim.death_reason, "form": sim.death_form, "time": int(sim.time)}


func finish(save: Dictionary) -> Dictionary:
	if _finished:
		return banked
	_finished = true
	banked = Progress.bank_run(save, summary())
	return banked


func is_finished() -> bool:
	return _finished
