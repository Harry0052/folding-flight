extends Bot
## Captures the store-listing screenshots at full device resolution.
##   tools/run_bot.sh bot_store_shots.gd store/screenshots 430x932
## (430x932 has the same aspect ratio as the 1290x2796 output.)

const SIZE := Vector2i(1290, 2796)


func _piece(sim: FlightSim) -> String:
	return str(sim.course.segment(sim.segment_index())["id"])


## Waits until the plane is in piece `id` and `ahead` px into it.
func _into(sim: FlightSim, id: String, ahead: float, timeout: float = 240.0) -> void:
	await wait_until(func() -> bool:
		var seg := sim.course.segment(sim.segment_index())
		return sim.dead or (str(seg["id"]) == id and sim.x - float(seg["x0"]) > ahead), timeout)


func run() -> void:
	await wait_state("HOME")
	await wait(2.6)
	await shot_hires("01_home", SIZE)

	await tap_node("PlayButton")
	await wait_screen("game")
	await tap_node("GoButton")
	var sim: FlightSim = App.current.get("sim")
	App.current.set("autoplay", true)
	await _into(sim, "t_gate", 330.0)
	await shot_hires("02_first_flight", SIZE)
	await wait_until(func() -> bool: return App.state == "PLAYING" or sim.dead, 60.0)

	await _into(sim, "slot", 430.0)
	await shot_hires("03_dart_through_the_slot", SIZE)
	await _into(sim, "updraft", 300.0)
	await shot_hires("04_glider_on_rising_air", SIZE)
	await wait_until(func() -> bool: return sim.dead or str(sim.course.segment(sim.segment_index())["motif"]) == "city", 240.0)
	await _into(sim, "headwind", 330.0)
	await shot_hires("05_headwind_over_the_city", SIZE)
	expect(not sim.dead, "auto-pilot alive for the screenshots")

	App.current.set("autoplay", false)
	sim.set_hold(false)
	await wait_until(func() -> bool: return sim.dead, 30.0)
	await wait_screen("results", 10.0)
	await wait(1.0)
	await shot_hires("06_results", SIZE)

	Save.data["stamps"] = maxi(int(Save.data["stamps"]), 150)
	await tap_node("HomeButton")
	await wait_screen("home")
	await tap_node("WorkshopButton")
	await wait_screen("workshop")
	await wait(1.0)
	await shot_hires("07_workshop", SIZE)
	App.handle_back()
	await wait_screen("home")
	await tap_node("ShelfButton")
	await wait_screen("shelf")
	await wait(1.0)
	await shot_hires("08_postcards", SIZE)
