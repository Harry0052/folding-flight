class_name Glyph
extends Control
## Small drawn glyphs used in the HUD and menus: a stamp, a plane in one of
## its folds, a wind symbol.

var kind: String = "stamp"
var data: Dictionary = {}


func _init(p_kind: String = "stamp", p_size: float = 26.0, p_data: Dictionary = {}) -> void:
	kind = p_kind
	data = p_data
	custom_minimum_size = Vector2(p_size, p_size)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y)
	match kind:
		"stamp":
			PaperArt.stamp(self, c, r * 0.78, 0.1)
		"form":
			PaperArt.form_icon(self, c, r * 0.95, str(data.get("form", "glider")), data.get("paper", {}))
		"wind":
			PaperArt.wind_icon(self, c, r * 0.8, str(data.get("wind", "headwind")), data.get("color", Pal.PAPER))
