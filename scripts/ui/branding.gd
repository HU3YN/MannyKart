class_name Branding
extends RefCounted
## The game's name, in one place. The wordmark (launch logo and title) and every
## front-end screen render it from this text; no letters are drawn by hand or baked
## into images. The first word of GAME_TITLE is the hero word; the rest goes on a
## smaller, tracked-out second row. GAME_SUBTITLE, if set, adds a small third row.

const GAME_TITLE := "STARLIGHT CIRCUIT"
const GAME_SUBTITLE := ""


## The title in normal case for running text ("Starlight Circuit").
static func title_case() -> String:
	var out: PackedStringArray = []
	for w in GAME_TITLE.strip_edges().split(" ", false):
		out.append(w.substr(0, 1).to_upper() + w.substr(1).to_lower())
	return " ".join(out)
