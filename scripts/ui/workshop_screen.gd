extends Screen
## Workshop: spend banked stamps on paper, trails and destinations, and choose
## what to fly with. Every card is functional - nothing is a decorative lock.

const SECTIONS := [["paper", "PAPER"], ["trail", "TRAILS"], ["dest", "DESTINATIONS"]]

var _list: VBoxContainer
var _wallet: Label
var _burst: Burst
var _backdrop: FlightBackdrop


func _enter() -> void:
	App.set_state("HOME")
	_backdrop = FlightBackdrop.new({}, {}, "living", 0.78)
	add_child(_backdrop)
	_refresh_backdrop()

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("Workshop", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var wallet_row := UI.hbox(4)
	wallet_row.custom_minimum_size.x = 52
	wallet_row.alignment = BoxContainer.ALIGNMENT_END
	wallet_row.add_child(Glyph.new("stamp", 26.0))
	_wallet = UI.label("0", 20, Pal.PEACH, true)
	_wallet.name = "WalletLabel"
	wallet_row.add_child(_wallet)
	header.add_child(wallet_row)

	_list = UI.vbox(10)
	_list.name = "ItemList"
	col.add_child(UI.scroll(_list))
	_burst = Burst.new()
	add_child(_burst)
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	_wallet.text = str(int(Save.data["stamps"]))
	for section in SECTIONS:
		var slot: String = section[0]
		_list.add_child(UI.label(str(section[1]), 14, Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT))
		for item in Progress.items_in(slot):
			_list.add_child(_card(slot, item))
	var foot := UI.label("Stamps come only from the ones you collect on your flights.", 13, Pal.TEXT_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(foot)


func _card(slot: String, item: Dictionary) -> Control:
	var id := str(item["id"])
	var owned := Progress.owns(Save.data, id)
	var equipped := str(Save.data["equipped"][slot]) == id
	var cost := int(item["cost"])
	var short := cost - int(Save.data["stamps"])

	var card := UI.card(12.0, Pal.INK_SOFT if not equipped else Pal.ui()["surface_alt"], false)
	card.name = "Card_" + id
	if equipped:
		var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = Pal.PEACH
		sb.set_border_width_all(2)
	var row := UI.hbox(12)
	card.add_child(row)

	var preview := Control.new()
	preview.custom_minimum_size = Vector2(72, 72)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.draw.connect(func() -> void: _draw_preview(preview, slot, item, owned))
	row.add_child(preview)

	var info := UI.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var name_label := UI.label(str(item["name"]), 18, Pal.TEXT, true, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)
	var status := "In use" if equipped else ("Yours" if owned else ("%d stamps" % cost if short <= 0 else "Need %d more stamps" % short))
	var status_label := UI.label(status, 14, Pal.PEACH if equipped or (not owned and short <= 0) else Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT)
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(status_label)
	var note := str(item.get("text", ""))
	if slot == "dest" and owned:
		note += "  Best from here: %d m." % int((Save.data["best_by_dest"] as Dictionary).get(id, 0))
	if not note.is_empty():
		var note_label := UI.label(note, 13, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
		note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(note_label)
	row.add_child(info)

	var action: KitButton
	if equipped:
		action = UI.icon_button("check", 52.0, "secondary")
		action.disabled = true
	elif owned:
		action = UI.button("Use", "secondary")
		action.pressed.connect(func() -> void: _equip(id))
	elif short <= 0:
		action = UI.button("Get %d" % cost, "accent")
		action.pressed.connect(func() -> void: _buy(item))
	else:
		action = UI.icon_button("lock", 52.0, "ghost")
		action.sound = "deny"
		action.pressed.connect(func() -> void: App.toast("Collect %d more stamp%s to get %s" % [short, "" if short == 1 else "s", str(item["name"])]))
	action.name = "Action_" + id
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action)
	return card


func _refresh_backdrop() -> void:
	_backdrop.set_look(Progress.equipped_item(Save.data, "paper"), Progress.equipped_item(Save.data, "trail"), str(Progress.equipped_item(Save.data, "dest").get("motif", "living")))


func _equip(id: String) -> void:
	if Progress.equip(Save.data, id):
		Save.commit()
		Audio.play("equip")
		_refresh_backdrop()
		_rebuild()


func _buy(item: Dictionary) -> void:
	var id := str(item["id"])
	var sure: bool = await App.confirm("Get %s?" % str(item["name"]), "This uses %d of your %d stamps." % [int(item["cost"]), int(Save.data["stamps"])], "Get it", "Not now")
	if not sure:
		return
	if Progress.purchase(Save.data, id) != "ok":  # e.g. a double tap: the first purchase already went through
		_rebuild()
		return
	Progress.equip(Save.data, id)
	Save.flush()
	Audio.play("buy")
	App.haptic(30)
	_burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.PEACH, Pal.PAPER, Pal.BLUE_SOFT], 44)
	App.toast("%s is yours and in use" % str(item["name"]))
	_refresh_backdrop()
	_rebuild()


func _draw_preview(c: Control, slot: String, item: Dictionary, owned: bool) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	Draw.rounded_rect(c, r, Pal.INK_DEEP, 14.0)
	var inner := r.grow(-5.0)
	match slot:
		"paper":
			Draw.rounded_rect(c, inner, Color("4A5C70"), 10.0)
			PaperArt.form_icon(c, inner.get_center(), 50.0, "glider", item)
		"trail":
			Draw.rounded_rect(c, inner, Color("4A5C70"), 10.0)
			var style := str(item.get("style", "none"))
			var color := Color(str(item.get("color", "F9F5E9")))
			var pts := PackedVector2Array()
			for i in 14:
				var k := float(i) / 13.0
				pts.append(inner.position + Vector2(6.0 + 34.0 * k, 46.0 - 22.0 * k - sin(k * PI) * 9.0))
			for i in range(1, pts.size()):
				var k2 := float(i) / float(pts.size())
				if style == "ribbon":
					c.draw_line(pts[i - 1], pts[i], Draw.alpha(color, 0.9 * k2), 1.5 + 4.5 * k2, true)
				elif style == "dots" and i % 2 == 0:
					c.draw_circle(pts[i], 2.4, Draw.alpha(color, 0.9 * k2))
			PaperArt.form_icon(c, pts[pts.size() - 1] + Vector2(8, -4), 30.0, "dart", Progress.equipped_item(Save.data, "paper"))
		"dest":
			if str(item.get("motif", "living")) == "city":
				Draw.rounded_rect(c, inner, Color("BCD8EA"), 10.0)
				for k in 4:
					var h := 16.0 + 26.0 * PaperArt.hash01(k, 41)
					c.draw_rect(Rect2(inner.position.x + 4.0 + float(k) * 14.5, inner.end.y - 6.0 - h, 12.0, h), Color("407DB0") if k % 2 == 0 else Color("2D5B84"))
				c.draw_rect(Rect2(inner.position.x, inner.end.y - 8.0, inner.size.x, 8.0), Color("3A4A5C"))
			else:
				Draw.rounded_rect(c, inner, Color("E8DFC8"), 10.0)
				c.draw_rect(Rect2(inner.position.x + 8.0, inner.position.y + 9.0, 20.0, 16.0), Color("CFC2A2"))
				c.draw_rect(Rect2(inner.position.x + 11.0, inner.position.y + 12.0, 14.0, 10.0), Color("DCE5E6"))
				for k in 3:
					c.draw_rect(Rect2(inner.position.x + 36.0, inner.end.y - 16.0 - float(k) * 9.0, 20.0, 8.0), [Color("407DB0"), Color("F2A55A"), Color("3A4A5C")][k])
				c.draw_rect(Rect2(inner.position.x, inner.end.y - 8.0, inner.size.x, 8.0), Color("B58556"))
			PaperArt.form_icon(c, inner.position + Vector2(22.0, 34.0), 26.0, "glider", Progress.equipped_item(Save.data, "paper"))
	if not owned:
		Draw.rounded_rect(c, inner, Draw.alpha(Pal.INK_DEEP, 0.5), 10.0)
		c.draw_circle(Vector2(r.end.x - 15, r.position.y + 15), 12.0, Pal.INK_DEEP)
		c.draw_set_transform(Vector2(r.end.x - 23.5, r.position.y + 6.5), 0.0, Vector2(0.7, 0.7))
		KitIcon.paint(c, "lock", Pal.TEXT)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func on_back() -> bool:
	App.go("home")
	return true
