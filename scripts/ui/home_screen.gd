extends Screen
## Title screen: one prominent PLAY / CONTINUE button, a compact progress
## badge, and secondary entries for the workshop, the postcard shelf and settings.


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	var dest := Progress.equipped_item(Save.data, "dest")
	add_child(FlightBackdrop.new(Progress.equipped_item(Save.data, "paper"), Progress.equipped_item(Save.data, "trail"), str(dest.get("motif", "living")), 0.45))

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	var col := UI.vbox(10)
	safe.add_child(col)

	# top row: stamp album + settings
	var top := UI.hbox(8)
	col.add_child(top)
	var wallet := UI.card(0.0, Draw.alpha(Pal.INK, 0.8), false)
	wallet.name = "Wallet"
	var wsb := wallet.get_theme_stylebox("panel") as StyleBoxFlat
	wsb.set_corner_radius_all(26)
	wsb.content_margin_left = 12
	wsb.content_margin_right = 16
	wsb.content_margin_top = 8
	wsb.content_margin_bottom = 8
	var wrow := UI.hbox(6)
	wrow.add_child(Glyph.new("stamp", 26.0))
	wrow.add_child(UI.label("%d stamps" % int(Save.data["stamps"]), 18, Pal.PAPER, true))
	wallet.add_child(wrow)
	wallet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(wallet)
	top.add_child(UI.spacer(true))
	var settings := UI.icon_button("gear", 52.0, "secondary")
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: Panels.open_settings())
	top.add_child(settings)

	col.add_child(UI.spacer(false, Vector2(0, 14)))
	# the logo keeps its size with "Larger text" (it is big already) and shrinks to fit a narrow screen
	var t1 := UI.fit(UI.title("FOLDING", 60.0 / UI.text_scale, Pal.PAPER))
	_outlined(t1)
	col.add_child(t1)
	var t2 := UI.fit(UI.title("FLIGHT", 60.0 / UI.text_scale, Pal.PEACH))
	_outlined(t2)
	col.add_child(t2)
	var tag := UI.label("Three folds. One long flight.", 17, Pal.PAPER, true)
	_outlined(tag, 6)
	col.add_child(tag)
	col.add_child(UI.spacer(true))

	# progress badge
	if int(Save.data["best_distance"]) > 0:
		var badge := UI.card(12.0, Draw.alpha(Pal.INK, 0.8), false)
		badge.name = "BestBadge"
		var brow := UI.hbox(10)
		brow.alignment = BoxContainer.ALIGNMENT_CENTER
		brow.add_child(KitIcon.new("trophy", Pal.PEACH, 24))
		brow.add_child(UI.label("Best flight %d m   |   %d of %d postcards" % [int(Save.data["best_distance"]), (Save.data["postcards"] as Array).size(), GameData.postcards().size()], 16, Pal.PAPER, true))
		badge.add_child(brow)
		col.add_child(badge)

	# the one prominent call to action
	var resumable := Progress.has_resumable_session(Save.data)
	var play := UI.button("CONTINUE FLIGHT" if resumable else "PLAY", "primary", "play")
	play.name = "PlayButton"
	play.custom_minimum_size.y = 68
	play.pressed.connect(func() -> void: App.go("game", {"resume": resumable}))
	col.add_child(play)
	if resumable:
		var session: Dictionary = Save.data["session"]
		var note := UI.label("Saved at %d m with %d stamps" % [int(session["meters"]), int(session["stamps"])], 14, Pal.PAPER, true)
		_outlined(note, 5)
		col.add_child(note)
		var fresh := UI.button("New flight", "secondary", "retry")
		fresh.name = "NewRunButton"
		fresh.pressed.connect(func() -> void: App.go("game", {"resume": false}))
		col.add_child(fresh)

	var row := UI.hbox(10)
	col.add_child(row)
	var workshop := UI.button("Workshop", "secondary", "shirt")
	workshop.name = "WorkshopButton"
	workshop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workshop.pressed.connect(func() -> void: App.go("workshop"))
	row.add_child(workshop)
	var shelf := UI.button("Postcards", "secondary", "book")
	shelf.name = "ShelfButton"
	shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf.pressed.connect(func() -> void: App.go("shelf"))
	row.add_child(shelf)
	var can_buy := Progress.affordable_item(Save.data)
	if not can_buy.is_empty():
		var tip := UI.label("You have enough stamps for %s" % str(can_buy["name"]), 14, Pal.PEACH, true)
		tip.name = "ShopTip"
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_outlined(tip, 5)
		col.add_child(tip)
	col.add_child(UI.spacer(false, Vector2(0, 4)))

	Fx.rise_in(play, 0.05)
	Fx.rise_in(row, 0.12)


func _outlined(l: Label, width: int = 12) -> void:
	l.add_theme_color_override("font_outline_color", Pal.INK)
	l.add_theme_constant_override("outline_size", width)


func on_back() -> bool:
	return false
