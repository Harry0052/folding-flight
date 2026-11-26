class_name GameData
extends RefCounted
## Loads the authored JSON content (tuning, course set pieces, unlock catalog).

static var tuning: Dictionary = {}
static var segments: Dictionary = {}
static var catalog: Dictionary = {}


static func load_all() -> void:
	tuning = read_json("res://data/tuning.json")
	segments = read_json("res://data/segments.json")
	catalog = read_json("res://data/catalog.json")


static func ensure_loaded() -> void:
	if tuning.is_empty():
		load_all()


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: %s is missing or not a JSON object" % path)
		return {}
	return parsed


static func form(id: String) -> Dictionary:
	ensure_loaded()
	return (tuning["forms"] as Dictionary).get(id, {})


static func form_ids() -> Array:
	ensure_loaded()
	return tuning["form_order"]


static func postcards() -> Array:
	ensure_loaded()
	return catalog.get("postcards", [])


static func postcard(id: String) -> Dictionary:
	for pc in postcards():
		if str(pc["id"]) == id:
			return pc
	return {}


## A fresh course for one flight.
static func make_course(seed_value: int, with_tutorial: bool = false, motif: String = "living") -> CourseGen:
	ensure_loaded()
	return CourseGen.new(seed_value, tuning, segments, with_tutorial, motif)
