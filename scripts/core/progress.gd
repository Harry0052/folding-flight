class_name Progress
extends RefCounted
## StampAlbum and the rest of the persistent rules: banked stamps, unlocks,
## bests, flight postcards and the resumable session. Pure functions on the
## save Dictionary; a flight pays out exactly once (keyed by run id).

const SAVE_VERSION := 1

const DEFAULTS := {
	"settings": {"flight_assist": true, "left_handed": false},
	"stamps": 0,
	"lifetime_stamps": 0,
	"total_flights": 0,
	"total_folds": 0,
	"best_distance": 0,
	"best_score": 0,
	"best_combo": 0,
	"best_by_dest": {},
	"postcards": [],
	"equipped": {"dest": "dest_living", "paper": "paper_plain", "trail": "trail_none"},
	"unlocked_content_ids": ["dest_living", "paper_plain", "trail_none"],
	"next_run_id": 1,
	"last_banked_run_id": 0,
	"session": {
		"active": false, "run_id": 0, "seed": 1, "dest": "dest_living", "lead": false,
		"segment": 0, "meters": 0, "stamps": 0, "trick_points": 0, "tricks": 0, "best_combo": 0, "folds": 0, "bounces_left": 0,
	},
}
const FREE_IDS: PackedStringArray = ["dest_living", "paper_plain", "trail_none"]
const SLOT_LISTS := {"dest": "destinations", "paper": "papers", "trail": "trails"}
const SESSION_COUNTERS: PackedStringArray = ["segment", "meters", "stamps", "trick_points", "tricks", "best_combo", "folds", "bounces_left"]


static func sanitize(d: Dictionary) -> void:
	for key in ["stamps", "lifetime_stamps", "total_flights", "total_folds", "best_distance", "best_score", "best_combo", "last_banked_run_id"]:
		d[key] = maxi(0, int(d[key]))
	d["lifetime_stamps"] = maxi(int(d["lifetime_stamps"]), int(d["stamps"]))
	d["next_run_id"] = maxi(int(d["last_banked_run_id"]) + 1, int(d["next_run_id"]))
	var unlocked: Array = d["unlocked_content_ids"]
	for id in FREE_IDS:
		if not unlocked.has(id):
			unlocked.append(id)
	var equipped: Dictionary = d["equipped"]
	for slot in SLOT_LISTS:
		var id := str(equipped.get(slot, ""))
		if find_item(id).is_empty() or not unlocked.has(id) or slot_of(id) != slot:
			equipped[slot] = str((DEFAULTS["equipped"] as Dictionary)[slot])
	var bests: Dictionary = d["best_by_dest"]
	for key in bests.keys():
		if typeof(bests[key]) not in [TYPE_INT, TYPE_FLOAT] or slot_of(str(key)) != "dest":
			bests.erase(key)
		else:
			bests[key] = maxi(0, int(bests[key]))
	var cards: Array = []
	if typeof(d["postcards"]) == TYPE_ARRAY:
		for id in d["postcards"]:
			if typeof(id) == TYPE_STRING and not cards.has(id) and not GameData.postcard(id).is_empty():
				cards.append(id)
	d["postcards"] = cards
	earn_due_postcards(d)  # a save never holds fewer postcards than its records have earned
	var session: Dictionary = d["session"]
	for key in SESSION_COUNTERS + PackedStringArray(["run_id"]):
		session[key] = maxi(0, int(session[key]))
	if slot_of(str(session["dest"])) != "dest":
		session["dest"] = "dest_living"
		session["active"] = false
	if bool(session["active"]) and int(session["run_id"]) <= int(d["last_banked_run_id"]):
		session["active"] = false


# ---- catalog ---------------------------------------------------------------
static func find_item(id: String) -> Dictionary:
	GameData.ensure_loaded()
	for list_name in SLOT_LISTS.values():
		for item in GameData.catalog.get(list_name, []):
			if str(item["id"]) == id:
				return item
	return {}


static func slot_of(id: String) -> String:
	GameData.ensure_loaded()
	for slot in SLOT_LISTS:
		for item in GameData.catalog.get(SLOT_LISTS[slot], []):
			if str(item["id"]) == id:
				return slot
	return ""


static func items_in(slot: String) -> Array:
	GameData.ensure_loaded()
	return GameData.catalog.get(str(SLOT_LISTS.get(slot, "")), [])


static func owns(d: Dictionary, id: String) -> bool:
	return (d["unlocked_content_ids"] as Array).has(id)


static func equipped_item(d: Dictionary, slot: String) -> Dictionary:
	return find_item(str((d["equipped"] as Dictionary)[slot]))


## The cheapest thing the player can afford but does not own yet ({} if none).
static func affordable_item(d: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	for slot in SLOT_LISTS:
		for item in items_in(slot):
			if not owns(d, str(item["id"])) and int(item["cost"]) <= int(d["stamps"]):
				if best.is_empty() or int(item["cost"]) < int(best["cost"]):
					best = item
	return best


## Returns "ok", "owned", "poor" or "unknown".
static func purchase(d: Dictionary, id: String) -> String:
	var item := find_item(id)
	if item.is_empty():
		return "unknown"
	if owns(d, id):
		return "owned"
	var cost := int(item["cost"])
	if int(d["stamps"]) < cost:
		return "poor"
	d["stamps"] = int(d["stamps"]) - cost
	(d["unlocked_content_ids"] as Array).append(id)
	return "ok"


static func equip(d: Dictionary, id: String) -> bool:
	var slot := slot_of(id)
	if slot.is_empty() or not owns(d, id):
		return false
	(d["equipped"] as Dictionary)[slot] = id
	return true


# ---- postcards ------------------------------------------------------------------
## The saved number a postcard is earned with. "best_at:<dest id>" = best distance from that destination.
static func stat_value(d: Dictionary, stat: String) -> int:
	if stat.begins_with("best_at:"):
		return int((d["best_by_dest"] as Dictionary).get(stat.trim_prefix("best_at:"), 0))
	return int(d.get(stat, 0)) if typeof(d.get(stat, 0)) in [TYPE_INT, TYPE_FLOAT] else 0


static func has_postcard(d: Dictionary, id: String) -> bool:
	return (d["postcards"] as Array).has(id)


## Progress towards a postcard, capped at what it needs.
static func postcard_progress(d: Dictionary, pc: Dictionary) -> int:
	return mini(stat_value(d, str(pc["stat"])), int(pc["need"]))


## Puts every postcard the records have earned on the shelf. Returns the new ones.
static func earn_due_postcards(d: Dictionary) -> Array:
	var shelf: Array = d["postcards"]
	var fresh: Array = []
	for pc in GameData.postcards():
		if not shelf.has(str(pc["id"])) and stat_value(d, str(pc["stat"])) >= int(pc["need"]):
			shelf.append(str(pc["id"]))
			fresh.append(pc)
	return fresh


# ---- flights -------------------------------------------------------------------
static func seed_for_run(run_id: int) -> int:
	GameData.ensure_loaded()
	return 1 + ((run_id * 7 + 3) % int(GameData.tuning["seed_pool"]))


static func begin_run(d: Dictionary, with_tutorial: bool = false) -> int:
	var run_id := int(d["next_run_id"])
	d["next_run_id"] = run_id + 1
	d["session"] = {
		"active": true, "run_id": run_id, "seed": seed_for_run(run_id), "dest": str((d["equipped"] as Dictionary)["dest"]), "lead": with_tutorial,
		"segment": 0, "meters": 0, "stamps": 0, "trick_points": 0, "tricks": 0, "best_combo": 0, "folds": 0, "bounces_left": 0,
	}
	return run_id


static func checkpoint(d: Dictionary, run_id: int, cp: Dictionary) -> void:
	var session: Dictionary = d["session"]
	if not bool(session["active"]) or int(session["run_id"]) != run_id:
		return
	for key in SESSION_COUNTERS:
		session[key] = int(cp.get(key, session[key]))


static func has_resumable_session(d: Dictionary) -> bool:
	var session: Dictionary = d["session"]
	return bool(session["active"]) and int(session["run_id"]) > int(d["last_banked_run_id"]) and int(session["segment"]) > 0


static func score_of(meters: int, trick_points: int, stamps: int) -> int:
	GameData.ensure_loaded()
	var s: Dictionary = GameData.tuning["score"]
	return meters * int(s["per_meter"]) + trick_points + stamps * int(s["stamp"])


## Pays out a finished flight exactly once.
## summary = {run_id, score, meters, stamps, folds, best_combo, dest}
static func bank_run(d: Dictionary, summary: Dictionary) -> Dictionary:
	var run_id := int(summary.get("run_id", 0))
	if run_id <= int(d["last_banked_run_id"]):
		return {"banked": false, "stamps": 0, "new_best": false, "postcards": []}
	var got := maxi(0, int(summary.get("stamps", 0)))
	var score := maxi(0, int(summary.get("score", 0)))
	var meters := maxi(0, int(summary.get("meters", 0)))
	d["last_banked_run_id"] = run_id
	d["stamps"] = int(d["stamps"]) + got
	d["lifetime_stamps"] = int(d["lifetime_stamps"]) + got
	d["total_flights"] = int(d["total_flights"]) + 1
	d["total_folds"] = int(d["total_folds"]) + maxi(0, int(summary.get("folds", 0)))
	var new_best := meters > int(d["best_distance"])
	d["best_distance"] = maxi(int(d["best_distance"]), meters)
	d["best_score"] = maxi(int(d["best_score"]), score)
	d["best_combo"] = maxi(int(d["best_combo"]), int(summary.get("best_combo", 0)))
	var dest := str(summary.get("dest", "dest_living"))
	if slot_of(dest) == "dest":
		var bests: Dictionary = d["best_by_dest"]
		bests[dest] = maxi(int(bests.get(dest, 0)), meters)
	var session: Dictionary = d["session"]
	if int(session["run_id"]) == run_id:
		session["active"] = false
	return {"banked": true, "stamps": got, "new_best": new_best, "postcards": earn_due_postcards(d)}


## Banks a flight that never reached its result screen (app closed, or a new flight started).
static func bank_interrupted(d: Dictionary) -> Dictionary:
	var session: Dictionary = d["session"]
	if not bool(session["active"]):
		return {"banked": false, "stamps": 0, "new_best": false, "postcards": []}
	return bank_run(d, {"run_id": int(session["run_id"]), "meters": int(session["meters"]), "stamps": int(session["stamps"]),
		"folds": int(session["folds"]), "best_combo": int(session["best_combo"]), "dest": str(session["dest"]),
		"score": score_of(int(session["meters"]), int(session["trick_points"]), int(session["stamps"]))})
