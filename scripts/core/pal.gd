class_name Pal
extends RefCounted
## Folding Flight colour tokens (from the blueprint) and the shades derived from them.

const PAPER := Color("F9F5E9")
const BLUE := Color("407DB0")
const PEACH := Color("F2A55A")
const INK := Color("273340")
## Derived.
const PAPER_SHADE := Color("E4DCC6")
const PAPER_DEEP := Color("C9BFA4")
const BLUE_DEEP := Color("2D5B84")
const BLUE_SOFT := Color("8FB6D6")
const SKY := Color("CFE3F0")
const INK_SOFT := Color("3A4A5C")
const INK_DEEP := Color("1B242E")
const TEXT := Color("F9F5E9")
const TEXT_DIM := Color("B7C2CC")
const DANGER := Color("E0604F")
const MINT := Color("7CC6A0")


static func ui() -> Dictionary:
	return {
		"bg": INK, "surface": INK_SOFT, "surface_alt": Color("4A5C70"),
		"primary": PEACH, "on_primary": Color("3A2206"),
		"accent": BLUE, "on_accent": PAPER,
		"text": TEXT, "text_dim": TEXT_DIM,
		"danger": DANGER, "success": MINT, "outline": Color("5C7088"),
	}


static func hex(value: Variant) -> Color:
	return Color(str(value))
