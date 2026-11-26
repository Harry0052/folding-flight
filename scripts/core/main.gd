extends Node
## Boot: load content and the save file, configure the UI kit, start the flow.


func _ready() -> void:
	GameData.load_all()
	Save.setup(Progress.DEFAULTS, Progress.SAVE_VERSION, Callable(), Progress.sanitize)
	var font: FontFile = load("res://assets/fonts/Quicksand-Variable.ttf")
	UI.configure(Pal.ui(), UI.weight(font, 600), UI.weight(font, 700), UI.weight(font, 700), 18.0)
	UI.text_scale = 1.15 if bool(Save.setting("large_text", false)) else 1.0

	App.start(self, {
		"screens": {
			"home": load("res://scenes/home.tscn"),
			"game": load("res://scenes/game.tscn"),
			"results": load("res://scenes/results.tscn"),
			"workshop": load("res://scenes/workshop.tscn"),
			"shelf": load("res://scenes/shelf.tscn"),
		},
		"first": "home",
		"bg": Pal.INK,
		"pause_modal": _pause_modal,
		"how_to_play": _replay_tutorial,
		"extra_toggles": [
			{"label": "Flight assist (one warning bounce)", "key": "flight_assist", "icon": "shield"},
			{"label": "FOLD button on the left", "key": "left_handed", "icon": "hand"},
		],
		"version": "Folding Flight %s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0")),
		"credits": "Folding Flight\nGame design, code, art and sound are original to this project.\n\nFont: Quicksand, used under the SIL Open Font License 1.1.",
	})


func _replay_tutorial() -> void:
	Save.data["tutorial_complete"] = false
	Save.commit()
	App.go("game", {})


## Pause menu. Leaving keeps the flight resumable; starting over ends it (stamps
## already collected stay in the album), so that one asks for confirmation.
func _pause_modal() -> KitModal:
	var m := KitModal.new("Paused", true, 340.0)
	m.add_button("Resume", "primary", "resume", Callable(), "play")
	m.add_action("New flight", "secondary", func() -> void:
		var sure: bool = await App.confirm("Start a new flight?", "This flight ends here. Stamps you have collected go into your album.", "New flight", "Keep flying")
		if sure and App.current != null and App.current.has_method("restart"):
			App.current.call("restart"), "retry", "PauseNewRun")
	m.add_action("Settings", "secondary", func() -> void: Panels.open_settings(), "gear")
	m.add_action("Save & go home", "ghost", func() -> void:
		if App.current != null and App.current.has_method("leave_to_home"):
			App.current.call("leave_to_home"), "home", "PauseHome")
	return m
