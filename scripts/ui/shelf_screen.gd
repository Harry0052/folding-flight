extends Screen
## Postcard shelf: every flight postcard, earned ones in colour, the rest with
## real progress from the save file towards what earns them.


func _enter() -> void:
	App.set_state("HOME")
	var dest := Progress.equipped_item(Save.data, "dest")
	add_child(FlightBackdrop.new(Progress.equipped_item(Save.data, "paper"), Progress.equipped_item(Save.data, "trail"), str(dest.get("motif", "living")), 0.78))

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var cards := GameData.postcards()
	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("Postcards", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var count := UI.label("%d/%d" % [(Save.data["postcards"] as Array).size(), cards.size()], 20, Pal.PEACH, true, HORIZONTAL_ALIGNMENT_RIGHT)
	count.name = "ShelfCount"
	count.custom_minimum_size.x = 52
	header.add_child(count)

	var list := UI.vbox(10)
	list.name = "ShelfList"
	col.add_child(UI.scroll(list))
	for i in cards.size():
		list.add_child(_card(cards[i], i))
	var foot := UI.label("Postcards are earned by flying. They cannot be bought.", 13, Pal.TEXT_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(foot)


func _card(pc: Dictionary, index: int) -> Control:
	var id := str(pc["id"])
	var earned := Progress.has_postcard(Save.data, id)
	var card := UI.card(12.0, Pal.ui()["surface_alt"] if earned else Pal.INK_SOFT, false)
	card.name = "Card_" + id
	var row := UI.hbox(12)
	card.add_child(row)
	var art := Control.new()
	art.custom_minimum_size = Vector2(96, 66)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func() -> void: PaperArt.postcard(art, Rect2(Vector2.ZERO, art.size), index, earned))
	row.add_child(art)
	var info := UI.vbox(3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	var name_label := UI.label(str(pc["title"]), 18, Pal.TEXT if earned else Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.name = "Title"
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)
	var text := UI.label(str(pc["text"]), 14, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(text)
	if earned:
		var got := UI.label("On your shelf", 13, Pal.MINT, true, HORIZONTAL_ALIGNMENT_LEFT)
		got.name = "Status"
		info.add_child(got)
	else:
		var have := Progress.postcard_progress(Save.data, pc)
		var need := int(pc["need"])
		var bar := KitBar.new(float(have) / float(maxi(1, need)), Pal.PEACH, 8.0)
		info.add_child(bar)
		var progress := UI.label("%d of %d" % [have, need], 13, Pal.PEACH, true, HORIZONTAL_ALIGNMENT_LEFT)
		progress.name = "Status"
		info.add_child(progress)
	return card


func on_back() -> bool:
	App.go("home")
	return true
