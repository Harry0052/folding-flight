extends Screen
## Flight summary: says what happened and why, shows the stamps that reached
## the album (only if any did) and any postcards earned, and offers an instant retry.

const HEADINGS := {"ground": "TOUCHDOWN", "stack": "CRASH LANDING", "hanger": "CRASH LANDING", "floater": "BUMPED OUT"}
const REASONS := {
	"ground": "The %s came down on the floor. Hold a little sooner to climb.",
	"stack": "The %s flew into a stack. Line up with the gap before you reach it.",
	"hanger": "The %s hit a piece hanging from above. Let go a little sooner to sink.",
	"floater": "The %s bumped a floating piece. Fly the open side of it.",
}


func _enter() -> void:
	App.set_state("RESULTS")
	var summary: Dictionary = screen_args.get("summary", {})
	var banked: Dictionary = screen_args.get("banked", {})
	var paid := bool(banked.get("banked", false))
	var got := int(banked.get("stamps", 0)) if paid else 0
	var cards: Array = banked.get("postcards", []) if paid else []
	var new_best := bool(banked.get("new_best", false))
	var reason_id := str(summary.get("reason", ""))
	var form_name := str(GameData.form(str(summary.get("form", "glider"))).get("name", "plane")).to_lower()

	var dest := Progress.find_item(str(summary.get("dest", "dest_living")))
	add_child(FlightBackdrop.new(Progress.equipped_item(Save.data, "paper"), Progress.equipped_item(Save.data, "trail"), str(dest.get("motif", "living")), 0.72))
	var burst := Burst.new()
	add_child(burst)

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	# the summary scrolls if a small screen (or larger text) cannot show all of it; the buttons stay pinned below
	var page := UI.scroll_page(safe, 10.0)
	var col: VBoxContainer = page["body"]
	var actions: VBoxContainer = page["actions"]

	var heading := UI.title(str(HEADINGS.get(reason_id, "FLIGHT ENDED")), 40, Pal.DANGER if not reason_id.is_empty() else Pal.PAPER)
	UI.fit(heading)  # never wider than the screen, whatever the text size
	heading.name = "Heading"
	heading.add_theme_color_override("font_outline_color", Pal.INK)
	heading.add_theme_constant_override("outline_size", 10)
	col.add_child(heading)
	var why := str(REASONS[reason_id]) % form_name if REASONS.has(reason_id) else "This flight was ended early."
	var reason := UI.label(why, 15, Pal.PAPER, true)
	reason.name = "ReasonLabel"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.add_theme_color_override("font_outline_color", Pal.INK)
	reason.add_theme_constant_override("outline_size", 6)
	col.add_child(reason)

	var card := UI.card(18.0, Draw.alpha(Pal.INK_SOFT, 0.96))
	card.name = "SummaryCard"
	col.add_child(card)
	var body := UI.vbox(7)
	card.add_child(body)
	body.add_child(UI.label("DISTANCE", 14, Pal.TEXT_DIM, true))
	var distance := UI.title("%d m" % int(summary.get("meters", 0)), 54, Pal.PAPER)
	UI.fit(distance)  # never wider than the screen, whatever the text size
	distance.name = "DistanceValue"
	body.add_child(distance)
	if new_best:
		var nb := UI.center(UI.badge("NEW BEST", Pal.PEACH, Color("3A2206"), 15))
		nb.name = "NewBestBadge"
		body.add_child(nb)
	else:
		body.add_child(UI.label("Best %d m" % int(Save.data["best_distance"]), 15, Pal.TEXT_DIM, true))
	body.add_child(_rule())
	var score := _stat("Score", str(int(summary.get("score", 0))))
	score.name = "ScoreRow"
	body.add_child(score)
	var tricks := int(summary.get("tricks", 0))
	body.add_child(_stat("Tricks", "%d%s" % [tricks, "  (best combo x%d)" % int(summary.get("best_combo", 0)) if int(summary.get("best_combo", 0)) >= 2 else ""]))
	body.add_child(_stat("Folds", str(int(summary.get("folds", 0)))))
	body.add_child(_rule())
	if got > 0:
		var rrow := UI.hbox(8)
		rrow.name = "RewardRow"
		rrow.alignment = BoxContainer.ALIGNMENT_CENTER
		rrow.add_child(Glyph.new("stamp", 30.0))
		var rl := UI.label("+%d stamp%s in your album (%d in all)" % [got, "" if got == 1 else "s", int(Save.data["stamps"])], 15, Pal.PEACH, true)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rrow.add_child(rl)
		body.add_child(rrow)
	else:
		var tip := UI.body("No stamps this time. Fly through the little stamps to collect them.", 15)
		tip.name = "NoRewardTip"
		body.add_child(tip)
	if not cards.is_empty():
		# new postcards: one compact row however many there are
		var crow := UI.hbox(6)
		crow.name = "PostcardRow"
		crow.alignment = BoxContainer.ALIGNMENT_CENTER
		var all := GameData.postcards()
		for k in mini(cards.size(), 4):
			var thumb := Control.new()
			thumb.custom_minimum_size = Vector2(48, 34)
			thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var index := all.find(cards[k])
			thumb.draw.connect(func() -> void: PaperArt.postcard(thumb, Rect2(Vector2.ZERO, thumb.size), index, true))
			crow.add_child(thumb)
		body.add_child(crow)
		var names: PackedStringArray = []
		for pc in cards:
			names.append(str(pc["title"]))
		var cl := UI.label("New postcard%s: %s" % ["" if cards.size() == 1 else "s", ", ".join(names)], 15, Pal.MINT, true)
		cl.name = "PostcardLabel"
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(cl)

	var retry := UI.button("RETRY", "primary", "retry")
	retry.name = "RetryButton"
	retry.custom_minimum_size.y = 66
	retry.pressed.connect(func() -> void: App.go("game", {}))
	actions.add_child(retry)
	var row := UI.hbox(10)
	actions.add_child(row)
	var home := UI.button("Home", "secondary", "home")
	home.name = "HomeButton"
	home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home.pressed.connect(func() -> void: App.go("home"))
	row.add_child(home)
	if not cards.is_empty():
		var shelf := UI.button("Postcards", "accent", "book")
		shelf.name = "ShelfButton"
		shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shelf.pressed.connect(func() -> void: App.go("shelf"))
		row.add_child(shelf)
	else:
		var can_buy := not Progress.affordable_item(Save.data).is_empty()
		var shop := UI.button("Workshop", "accent" if can_buy else "secondary", "shirt")
		shop.name = "WorkshopButton"
		shop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shop.pressed.connect(func() -> void: App.go("workshop"))
		row.add_child(shop)

	Fx.rise_in(card, 0.05)
	Fx.rise_in(retry, 0.15)
	if new_best or not cards.is_empty():
		Audio.play("new_best")
		burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.PEACH, Pal.PAPER, Pal.BLUE_SOFT], 46)
	elif got > 0:
		Audio.play("stamp")


func _stat(label_text: String, value: String) -> HBoxContainer:
	var row := UI.hbox(8)
	var l := UI.label(label_text, 16, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UI.label(value, 17, Pal.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT))
	return row


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Draw.alpha(Pal.PAPER, 0.12)
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func on_back() -> bool:
	App.go("home")
	return true
