extends Node
## Global game state, settings, input map, audio and scene switching.
## Autoloaded as "Game".

const RIVALS := 7         # racers beside the player in a normal race (8 karts)
## Keep existing saved character IDs stable. Only the picker sorts the All Stars first.
const GUESTS := preload("res://scripts/drivers/marquee.gd").GUESTS
const ALL_STARS := preload("res://scripts/drivers/all_stars.gd").RACERS
const TOUR_RACERS: Array[Dictionary] = [
	{"name":"Remy", "weight":"medium", "chassis":"mistral", "kart":Color("1e4b50"), "body":Color("ba6c40"), "accent":Color("ffc478"), "trait":"pilot", "tagline":"Flies the mail across the bay before breakfast."},
	{"name":"Lumi", "weight":"light", "kart":Color("7870cf"), "body":Color("9bc4ee"), "accent":Color("a1fff5"), "trait":"wings", "tagline":"Silent on the wing. Loud on the podium."},
	{"name":"Bram", "weight":"heavy", "kart":Color("136554"), "body":Color("cf813f"), "accent":Color("f8c46d"), "trait":"antlers", "tagline":"Keeps his medals on his antlers."},
	{"name":"Zuzu", "weight":"medium", "kart":Color("d63159"), "body":Color("d75a30"), "accent":Color("ffebcd"), "trait":"beanie", "tagline":"Knits a new lucky hat for every cup."},
]
const CHARACTERS: Array[Dictionary] = BASE_RACERS + GUESTS + ALL_STARS + TOUR_RACERS
const BASE_RACERS: Array[Dictionary] = [
	{"name": "Juke",   "body": Color("3c3f4a"), "kart": Color("ff7a1c"), "accent": Color("f6eedc"), "trait": "cap",      "weight": "medium", "tagline": "All style, all smile, all the way to first."},
	{"name": "Vela",   "body": Color("b9b1e6"), "kart": Color("c6f23a"), "accent": Color("2e3270"), "trait": "antennae", "weight": "light",  "tagline": "Lights up the night. Leaves you in the dark."},
	{"name": "Brick",  "body": Color("d6ab78"), "kart": Color("5b2fc0"), "accent": Color("ffc23a"), "trait": "flatcap",  "weight": "heavy",  "tagline": "Big heart. Bigger bumper."},
	{"name": "Riva",   "body": Color("ff9fb6"), "kart": Color("2f6bff"), "accent": Color("ffcf2e"), "trait": "gills",    "weight": "light",  "tagline": "Never stops smiling. Never stops drifting."},
	{"name": "Sorrel", "body": Color("c9592a"), "kart": Color("14a8a0"), "accent": Color("f3e6cf"), "trait": "headset",  "weight": "medium", "tagline": "Fixes engines between laps. Sometimes during."},
	{"name": "Pella",  "body": Color("f6f3ec"), "kart": Color("e63946"), "accent": Color("24315e"), "trait": "beanie",   "weight": "light",  "tagline": "First on the snow. First at the flag."},
	{"name": "Marlo",  "body": Color("7a4a2c"), "kart": Color("ffd23f"), "accent": Color("1fb8d0"), "trait": "visor",    "weight": "medium", "tagline": "Catches every wave. Mostly the ones you make."},
	{"name": "Cedar",  "body": Color("b07a4c"), "kart": Color("1e9a62"), "accent": Color("f6f3ec"), "trait": "pomelo",   "weight": "heavy",  "tagline": "Never in a hurry. Never in second."},
]

const WEIGHT_STATS := {
	"light":  {"accel": 1.12, "top": 0.975, "weight": 0.8},
	"medium": {"accel": 1.0,  "top": 1.0,   "weight": 1.0},
	"heavy":  {"accel": 0.9,  "top": 1.025, "weight": 1.3},
}

const SPEED_CLASSES := [
	{"name": "Chill", "top": 23.0, "ai": 0.90},
	{"name": "Fast",  "top": 28.0, "ai": 0.96},
	{"name": "Wild",  "top": 33.0, "ai": 1.0},
]

## How hard the bots are, picked apart from the speed class. skill scales an AI's
## cornering grip and how close it lines up rings; pace scales its top speed against
## the class's. Before this split the class set both (Chill 0.90, Fast 0.96, Wild 1.0).
const BOT_LEVELS := [
	{"name": "Easy",   "skill": 0.84, "pace": 0.95, "info": "Rivals brake early and leave gaps."},
	{"name": "Normal", "skill": 0.95, "pace": 1.0,  "info": "A fair fight on every lap."},
	{"name": "Hard",   "skill": 1.0,  "pace": 1.0,  "info": "Clean lines, no mistakes."},
]

const GRAPHICS_NAMES := ["Low", "High", "Ultra"]

const TRACK_NAMES := ["Sunset Lagoon", "Redrock Canyon", "Frostpeak Pass", "Midnight Causeway",
	# Horizons courses (proposal slots 0-23), with jumps, cannons, glides and water
	"Citrus Quay", "Clockwork Canyon", "Sugarpine Village", "Moonbell Summit",
	"Petalwind Downs", "Emberkeep", "Aurora Station", "Prism Overdrive",
	"Coral Canopy", "Sunstone Steps", "Lantern Hollow", "Encore Avenue",
	"Skyport Express", "Fossil Falls", "Tideglass Ruins", "Kitepeak Ridge",
	"Brassrail Junction", "Orchard Rapids", "Nimbus Regatta", "Starforge Loop",
	"Honeybell Vale", "Frostlight Palace", "Riviera Royale", "Sunlion Sands",
	# track 28: Starway Rally, one lap through Honeybell, Frostlight and Riviera
	"Starway Rally",
	# track 29: the same world with no race, its inner roads open, twelve stars to find
	"Starway Free Drive", "Koi Gardens", "Orbit Arcade"] + preload("res://scripts/tracks/tour/courses.gd").NAMES
## The classic tracks keep ids 0-3; Horizons proposal slot N is track 4 + N.
const CLASSIC_TRACKS := 4
const STARWAY_TRACK := 28
const FREE_DRIVE_TRACK := 29
## Elimination (its own Arcade mode, always on Starway): 24 karts, three laps, the
## field cut to 16 at the end of lap 1 and to 8 at the end of lap 2.
const RALLY_FIELD := 24
const RALLY_CUTS := [16, 8]
const ELIMINATION_LAPS := 3
## Elimination and Free Drive are Arcade modes with their own course, so neither
## Starway course (28, 29) sits in a cup: every cup is four races.
const CUPS := [
	{"name": "Manny Cup", "tracks": [0, 1, 2, 3]},
	{"name": "Harbor Cup", "tracks": [4, 5, 6, 7]},
	{"name": "Petal Cup", "tracks": [8, 9, 10, 11]},
	{"name": "Lantern Cup", "tracks": [12, 13, 14, 15]},
	{"name": "Skyport Cup", "tracks": [16, 17, 18, 19]},
	{"name": "Wayfarer Cup", "tracks": [20, 21, 22, 23]},
	{"name": "Marquee Cup", "tracks": [24, 25, 26, 27]},
	{"name": "Starway Cup", "tracks": [30, 31, 32, 33]},
]

const Fleet := preload("res://scripts/garage/fleet.gd")
const CHASSIS := Fleet.MODELS
## Small stat nudge for driving a body other than the racer's own.
const CHASSIS_MOD := {
	"light": {"accel": 0.05, "top": -0.01, "weight": -0.12},
	"medium": {"accel": 0.0, "top": 0.0, "weight": 0.0},
	"heavy": {"accel": -0.04, "top": 0.01, "weight": 0.15},
}
const PAINTS := [Color("e63946"), Color("ff8a2a"), Color("ffd23f"), Color("8ee04a"), Color("1fb5a8"),
	Color("2f6bff"), Color("8e44ff"), Color("ff6fb5"), Color("f4f1ff"), Color("2b2d42"),
	Color("7d183e"), Color("ff6754"), Color("ffbf8d"), Color("ffecc5"), Color("28cc6f"),
	Color("065347"), Color("70fadc"), Color("17d6ff"), Color("9cc6ff"), Color("162465"),
	Color("be96ff"), Color("db3479"), Color("a3afc4"), Color("17191f")]
const PAINT_NAMES := ["Cherry", "Tangerine", "Sunny", "Lime", "Teal", "Sky Blue", "Grape", "Bubblegum", "Snow", "Midnight",
	"Merlot", "Coral", "Apricot", "Ivory", "Emerald", "Pine", "Mint", "Lagoon", "Glacier", "Indigo", "Lilac", "Dragonfruit", "Titanium", "Onyx"]
const CUP_POINTS := [15, 12, 10, 8, 6, 4, 2, 1]
const MODE_NAMES := {"gp": "Grand Prix", "single": "Single Race", "time_trial": "Time Trial",
	"duel": "Duel", "pure": "Pure Race", "sprint": "Last Dash", "turbo": "Turbo Rush",
	"elimination": "Elimination", "free_drive": "Free Drive"}
## Modes that always race one course: no track select.
const FIXED_COURSE := {"elimination": STARWAY_TRACK, "free_drive": FREE_DRIVE_TRACK}

var track_index := 0
var player_character := BASE_RACERS.size() + GUESTS.size()  # Manny, first All Star
var speed_class := 1
var bot_level := 1
var laps := 3
var graphics := 1
var _base_m1 := false
const HEIGHT_LIMITS := [0, 540, 720, 900, 1080]
var height_limit := 0
var sun_shadows := true
var show_fps := false
const SETTINGS_VERSION := 3  # bump to reset old heavy video settings
var music_volume := 0.7
var sfx_volume := 0.9
var fullscreen := false
var kart_trim := -1
var kart_rim_color := -1
var kart_rim := 0
var kart_finish := 0
var kart_chassis := ""   # "" = the racer's own body
var kart_paint := -1     # index into PAINTS, -1 = the racer's own colour

# Game mode and Grand Prix state
var mode := "single"
var duel_opponent := -1
var cup_race := 0        # 0-based race number in the cup
var cup_index := 0       # which of CUPS is being raced
var cup_points: Array = []
var cup_prev: Array = []
var cup_last: Array = []
var cup_applied := false
var cup_field: Array[int] = []   # the cup's eight racers, player included
var cup_grid: Array[int] = []    # the last cup race's finishing order: the next race's grid
var menu_screen := ""    # screen the menu opens on ("" = title)
var menu_shots_dir := ""
var _fx_layer: CanvasLayer
var _fx: MenuTransition

# Test / screenshot automation (command line: -- --autotest  or  -- --shots=DIR)
var autotest := false
var perf := false
var perf_quick := false
var shots_dir := ""
var title_shot := false

var last_results: Array = []

var _sfx: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_last: Dictionary = {}   # sfx name -> msec it last started (stops identical double hits)
var _music: AudioStreamPlayer      # the track playing now
var _music_old: AudioStreamPlayer  # the one fading out during a crossfade
var _music_name := ""
var _music_db := -6.0
var _music_tw: Tween
var _duck_tw: Tween

const GRID_CUES := ["ui_paint", "ui_lock", "ui_grid"]
const SFX_NAMES := GRID_CUES + ["grandstand", "incoming", "beep", "go", "item_get", "tick", "boost", "spark", "hit", "bump", "lap",
	"final_lap", "finish", "rocket", "goo", "shield", "pop", "menu_move", "menu_select", "menu_back",
	"ui_toggle", "ui_start", "whoosh", "ui_whoosh", "ident", "boot_sting", "rev", "box", "hop",
	"engine", "engine_low", "engine_high", "skid", "wind", "dirt", "waves"]
const LOOP_SFX := ["engine", "engine_low", "engine_high", "skid", "wind", "dirt", "waves"]
## Front-end sounds go to the UI bus (no music ducking, their own level).
const UI_SFX := GRID_CUES + ["menu_move", "menu_select", "menu_back", "ui_toggle", "ui_start", "whoosh", "ui_whoosh",
	"ident", "boot_sting"]
## Mixer buses: name -> default level (dB) used if default_bus_layout.tres is missing.
## The Options "Sound FX" slider scales every bus but Music; "Music" scales Music.
const BUSES := {"Music": 2.0, "SFX": 0.5, "Engine": 0.0, "UI": 0.0, "Ambience": -1.0}
## Random pitch spread per sound, so repeats don't sound like a machine gun.
const SFX_VARY := {"bump": 0.07, "hop": 0.05, "menu_move": 0.02, "ui_toggle": 0.02, "tick": 0.03, "pop": 0.06,
	"hit": 0.04, "box": 0.05, "spark": 0.03, "boost": 0.03, "goo": 0.05, "rocket": 0.04}
## Jingles that dip the music while they play: [dip dB, seconds]. (Music also ducks a
## little under anything on the SFX bus via a sidechain compressor in the bus layout.)
const SFX_DUCK := {"beep": [-4.0, 0.45], "go": [-7.0, 1.4], "final_lap": [-12.0, 1.9], "lap": [-4.0, 0.8],
	"finish": [-9.0, 2.8], "hit": [-4.0, 0.7], "item_get": [-2.0, 0.4], "ui_start": [-6.0, 1.2]}
var _bus_base: Dictionary = {}


var _quitting := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		request_quit()


func request_quit(code := 0) -> void:
	if _quitting:
		return
	_quitting = true
	# Defer until the current input or physics callback has finished.
	_finish_quit.call_deferred(code)


func _finish_quit(code: int) -> void:
	var tree := get_tree()
	tree.paused = true
	for type in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for player in tree.root.find_children("*", type, true, false):
			player.stop()
	# Allow the mixer to retire stopped voices before resource teardown.
	# Fixed-FPS runs can advance many frames between two real mixer ticks.
	var deadline := Time.get_ticks_msec() + 120
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
	tree.quit(code)


func _ready() -> void:
	get_tree().auto_accept_quit = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_setup_audio()
	_setup_fx()
	load_settings()
	_parse_args()
	if OS.get_name() == "macOS":
		_base_m1 = is_base_m1(OS.get_processor_name(), RenderingServer.get_video_adapter_name())
	get_window().size_changed.connect(_resize_3d)
	apply_window()


func _parse_args() -> void:
	var vehicle := ""
	for a in OS.get_cmdline_user_args():
		if a == "--autotest":
			autotest = true
		elif a == "--perf-quick":
			# a few frames only: render counts on a slow software GPU
			autotest = true
			perf = true
			perf_quick = true
		elif a == "--perf":
			# real-time race that prints frame timings and render counts, then quits
			autotest = true
			perf = true
		elif a.begins_with("--shots="):
			shots_dir = a.substr(8)
			autotest = true
		elif a == "--title-shot":
			title_shot = true
		elif a.begins_with("--menu-shots="):
			menu_shots_dir = a.substr(13)
		elif a.begins_with("--mode="):
			var m := a.substr(7)
			mode = "time_trial" if m == "tt" else (m if MODE_NAMES.has(m) else "single")
		elif a.begins_with("--opponent="):
			duel_opponent = int(a.trim_prefix("--opponent="))
		elif a.begins_with("--char="):
			player_character = clampi(int(a.substr(7)), 0, CHARACTERS.size() - 1)
			reset_vehicle()
		elif a.begins_with("--vehicle=") and Fleet.index(a.substr(10)) >= 0:
			vehicle = a.substr(10)
		elif a.begins_with("--laps="):
			laps = clampi(int(a.substr(7)), 1, 9)
		elif a.begins_with("--bots="):
			bot_level = clampi(int(a.substr(7)), 0, BOT_LEVELS.size() - 1)
		elif a.begins_with("--class="):
			speed_class = clampi(int(a.substr(8)), 0, 2)
		elif a.begins_with("--track="):
			track_index = clampi(int(a.substr(8)), 0, TRACK_NAMES.size() - 1)
		elif a.begins_with("--gfx="):
			graphics = clampi(int(a.substr(6)), 0, 2)
	if vehicle != "":
		kart_chassis = vehicle
	if title_shot or menu_shots_dir != "":
		autotest = false
	elif autotest:
		if mode == "gp":
			var ti := track_index
			start_cup(cup_of(ti))
			cup_race = maxi(0, cup_tracks(cup_index).find(ti))
			track_index = cup_track(cup_race)
		call_deferred("start_race")


# ---------------------------------------------------------------- input

func _add_action(action: String, events: Array, deadzone := 0.25) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, deadzone)
	for e in events:
		InputMap.action_add_event(action, e)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _joy_button(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.device = -1
	return e


func _joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = -1
	return e


func _setup_input() -> void:
	_add_action("accelerate", [_key(KEY_W), _key(KEY_UP), _joy_button(JOY_BUTTON_A), _joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)], 0.2)
	_add_action("brake", [_key(KEY_S), _key(KEY_DOWN), _joy_button(JOY_BUTTON_B), _joy_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)], 0.2)
	_add_action("steer_left", [_key(KEY_A), _key(KEY_LEFT), _joy_axis(JOY_AXIS_LEFT_X, -1.0), _joy_button(JOY_BUTTON_DPAD_LEFT)], 0.18)
	_add_action("steer_right", [_key(KEY_D), _key(KEY_RIGHT), _joy_axis(JOY_AXIS_LEFT_X, 1.0), _joy_button(JOY_BUTTON_DPAD_RIGHT)], 0.18)
	_add_action("drift", [_key(KEY_SPACE), _key(KEY_SHIFT), _joy_button(JOY_BUTTON_RIGHT_SHOULDER)])
	_add_action("use_item", [_key(KEY_E), _key(KEY_CTRL), _key(KEY_F), _joy_button(JOY_BUTTON_LEFT_SHOULDER), _joy_button(JOY_BUTTON_X)])
	_add_action("look_back", [_key(KEY_Q), _joy_button(JOY_BUTTON_Y)])
	_add_action("pause", [_key(KEY_ESCAPE), _key(KEY_P), _joy_button(JOY_BUTTON_START)])
	_add_action("toggle_fullscreen", [_key(KEY_F11)])
	# Menu navigation with the stick as well as the d-pad.
	for pair in [["ui_left", JOY_AXIS_LEFT_X, -1.0], ["ui_right", JOY_AXIS_LEFT_X, 1.0],
			["ui_up", JOY_AXIS_LEFT_Y, -1.0], ["ui_down", JOY_AXIS_LEFT_Y, 1.0]]:
		if InputMap.has_action(pair[0]):
			InputMap.action_add_event(pair[0], _joy_axis(pair[1], pair[2]))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		fullscreen = not fullscreen
		apply_window()
		save_settings()


func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


# ---------------------------------------------------------------- settings

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		return
	player_character = clampi(cf.get_value("game", "character", player_character), 0, CHARACTERS.size() - 1)
	speed_class = clampi(cf.get_value("game", "speed_class", speed_class), 0, 2)
	bot_level = clampi(cf.get_value("game", "bot_level", bot_level), 0, BOT_LEVELS.size() - 1)
	track_index = clampi(cf.get_value("game", "track", track_index), 0, TRACK_NAMES.size() - 1)
	laps = clampi(cf.get_value("game", "laps", laps), 1, 9)
	graphics = clampi(cf.get_value("video", "graphics", graphics), 0, 2)
	if int(cf.get_value("video", "version", 0)) < SETTINGS_VERSION:
		graphics = 1  # older builds could leave a heavy preset saved
	height_limit = clampi(cf.get_value("video", "height_limit", 0), 0, HEIGHT_LIMITS.size() - 1)
	sun_shadows = bool(cf.get_value("video", "sun_shadows", true))
	show_fps = bool(cf.get_value("video", "show_fps", false))
	fullscreen = cf.get_value("video", "fullscreen", fullscreen)
	music_volume = cf.get_value("audio", "music", music_volume)
	sfx_volume = cf.get_value("audio", "sfx", sfx_volume)
	kart_chassis = str(cf.get_value("game", "kart_chassis", kart_chassis))
	if Fleet.index(kart_chassis) < 0:
		kart_chassis = ""
	kart_trim = clampi(int(cf.get_value("game", "kart_trim", -1)), -1, PAINTS.size() - 1)
	kart_rim_color = clampi(int(cf.get_value("game", "kart_rim_color", -1)), -1, PAINTS.size() - 1)
	kart_rim = clampi(int(cf.get_value("game", "kart_rim", 0)), 0, Fleet.RIMS.size() - 1)
	kart_finish = clampi(int(cf.get_value("game", "kart_finish", 0)), 0, Fleet.FINISHES.size() - 1)
	kart_paint = clampi(int(cf.get_value("game", "kart_paint", kart_paint)), -1, PAINTS.size() - 1)
	_load_favorites(cf)
	_apply_volumes()


## The rally and Free Drive are one lap whatever the Laps option says: the option is
## put aside for the race (and never saved over) and comes back when the race ends.
var _laps_keep := 0

func lock_laps(n: int) -> void:
	if _laps_keep == 0:
		_laps_keep = laps
	laps = n


func unlock_laps() -> void:
	if _laps_keep > 0:
		laps = _laps_keep
		_laps_keep = 0


## The race about to start is the Elimination mode (Starway, 24 karts, two cuts).
func is_rally() -> bool:
	return mode == "elimination"


## The race about to start is Starway Free Drive.
func is_free_drive() -> bool:
	return mode == "free_drive" or track_index == FREE_DRIVE_TRACK


## Elimination and Free Drive pick their own course.
func fixed_course() -> int:
	return int(FIXED_COURSE.get(mode, -1))


func save_settings() -> void:
	if autotest or menu_shots_dir != "":
		return
	var cf := ConfigFile.new()
	cf.set_value("game", "character", player_character)
	cf.set_value("game", "speed_class", speed_class)
	cf.set_value("game", "bot_level", bot_level)
	cf.set_value("game", "track", track_index)
	cf.set_value("game", "laps", _laps_keep if _laps_keep > 0 else laps)
	cf.set_value("game", "kart_chassis", kart_chassis)
	cf.set_value("game", "kart_trim", kart_trim)
	cf.set_value("game", "kart_rim_color", kart_rim_color)
	cf.set_value("game", "kart_rim", kart_rim)
	cf.set_value("game", "kart_finish", kart_finish)
	cf.set_value("game", "kart_paint", kart_paint)
	for id in favorites:
		cf.set_value("favorites", id, favorites[id])
	cf.set_value("video", "graphics", graphics)
	cf.set_value("video", "height_limit", height_limit)
	cf.set_value("video", "sun_shadows", sun_shadows)
	cf.set_value("video", "version", SETTINGS_VERSION)
	cf.set_value("video", "show_fps", show_fps)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.save("user://settings.cfg")


## Records use track, class and laps. Single Race and Grand Prix share the legacy key.
func best_time_key(track := -1) -> String:
	var ti := track_index if track < 0 else track
	var record_laps := 1 if mode == "sprint" or ti == FREE_DRIVE_TRACK else laps
	if mode == "elimination":
		record_laps = ELIMINATION_LAPS
	var k := "%d_%s_%d" % [ti, SPEED_CLASSES[speed_class]["name"], record_laps]
	match mode:
		"time_trial": return "tt_" + k
		"duel", "pure", "sprint", "turbo": return mode + "_" + k
		"elimination": return "elim_" + k
	return k


func get_best_time(track := -1) -> float:
	var cf := ConfigFile.new()
	if cf.load("user://records.cfg") != OK:
		return 0.0
	return cf.get_value("best", best_time_key(track), 0.0)


func get_best_lap(track := -1) -> float:
	var cf := ConfigFile.new()
	if cf.load("user://records.cfg") != OK:
		return 0.0
	return cf.get_value("best_lap", best_time_key(track), 0.0)


func submit_best_lap(t: float) -> bool:
	if autotest or t <= 0.0:
		return false
	var best := get_best_lap()
	if best <= 0.0 or t < best:
		var cf := ConfigFile.new()
		cf.load("user://records.cfg")
		cf.set_value("best_lap", best_time_key(), t)
		cf.save("user://records.cfg")
		return true
	return false


func submit_time(t: float) -> bool:
	if autotest:
		return false
	var best := get_best_time()
	if best <= 0.0 or t < best:
		var cf := ConfigFile.new()
		cf.load("user://records.cfg")
		cf.set_value("best", best_time_key(), t)
		cf.save("user://records.cfg")
		return true
	return false


# ---------------------------------------------------------------- audio

func _setup_audio() -> void:
	# The mixer normally comes from res://default_bus_layout.tres (Music with a sidechain
	# duck under SFX, SFX glue, Engine, UI, Ambience, limiter on Master). If that file is
	# missing, build the same buses here with their default levels.
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
			AudioServer.set_bus_volume_db(idx, BUSES[bus_name])
		_bus_base[bus_name] = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name))
	# A gentle glue compressor on the effects and a brick-wall limiter on the master,
	# so a pile-up of hits, boosts and jingles never clips or gets harsh.
	var si := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(si) == 0:
		var c := AudioEffectCompressor.new()
		c.threshold = -14.0
		c.ratio = 3.0
		c.attack_us = 3000.0
		c.release_ms = 160.0
		AudioServer.add_bus_effect(si, c)
	if AudioServer.get_bus_effect_count(0) == 0:
		if ClassDB.class_exists("AudioEffectHardLimiter"):
			var lim: AudioEffect = ClassDB.instantiate("AudioEffectHardLimiter")
			lim.set("ceiling_db", -0.6)
			AudioServer.add_bus_effect(0, lim)
		else:
			var lim2 := AudioEffectLimiter.new()
			lim2.ceiling_db = -0.6
			AudioServer.add_bus_effect(0, lim2)
	for n in SFX_NAMES:
		var path := "res://assets/audio/%s.wav" % n
		if ResourceLoader.exists(path):
			_sfx[n] = load(path)
			if n in LOOP_SFX:
				_make_loop(_sfx[n])
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.finished.connect(_on_music_finished.bind(m))
		add_child(m)
		if i == 0:
			_music = m
		else:
			_music_old = m
	_apply_volumes()


func _apply_volumes() -> void:
	for bus_name in BUSES:
		var bi := AudioServer.get_bus_index(bus_name)
		if bi < 0:
			continue
		var v := music_volume if bus_name == "Music" else sfx_volume
		var base: float = _bus_base.get(bus_name, BUSES[bus_name])
		AudioServer.set_bus_volume_db(bi, base + linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(bi, v <= 0.001)


func set_volumes(music: float, sfx: float) -> void:
	music_volume = clampf(music, 0.0, 1.0)
	sfx_volume = clampf(sfx, 0.0, 1.0)
	_apply_volumes()


func get_sfx(sfx_name: String) -> AudioStream:
	return _sfx.get(sfx_name)


func play_sfx(sfx_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if _quitting:
		return
	var s: AudioStream = _sfx.get(sfx_name)
	if s == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_sfx_last.get(sfx_name, -1000)) < 35:
		return  # the same sound twice in one moment only sounds louder and phasey
	_sfx_last[sfx_name] = now
	var v: float = SFX_VARY.get(sfx_name, 0.0)
	if v > 0.0:
		pitch *= randf_range(1.0 - v, 1.0 + v)
	var q: AudioStreamPlayer = null
	for p in _sfx_players:
		if not p.playing:
			q = p
			break
	if q == null:
		# All busy: take over the one that has played longest.
		q = _sfx_players[0]
		var best := -1.0
		for p in _sfx_players:
			if p.get_playback_position() > best:
				best = p.get_playback_position()
				q = p
	q.stream = s
	q.volume_db = volume_db
	q.pitch_scale = pitch
	q.bus = "UI" if sfx_name in UI_SFX else "SFX"
	q.play()
	if SFX_DUCK.has(sfx_name):
		var dk: Array = SFX_DUCK[sfx_name]
		duck_music(dk[0], dk[1])
	if sfx_name == "final_lap" and _music_name == "music_race":
		# the race theme steps up a gear once the fanfare has played
		get_tree().create_timer(1.6, true, false, true).timeout.connect(func() -> void:
			if _music_name == "music_race":
				play_music("music_race_final", _music_db, 0.35))


## Dip the music for a jingle, then bring it back.
func duck_music(db: float, secs: float) -> void:
	if _music == null or _music_name == "":
		return
	if _duck_tw:
		_duck_tw.kill()
	_duck_tw = create_tween().set_ignore_time_scale(true)
	_duck_tw.tween_property(_music, "volume_db", _music_db + db, 0.08)
	_duck_tw.tween_interval(secs)
	_duck_tw.tween_property(_music, "volume_db", _music_db, 0.6).set_trans(Tween.TRANS_SINE)


## Start a music loop, crossfading from whatever is playing.
func play_music(music_name: String, volume_db := -6.0, fade := 0.8) -> void:
	if _quitting:
		return
	if _music_name == music_name and _music.playing:
		return
	var path := music_path(music_name)
	if path == "":
		return
	if _music_tw:
		_music_tw.kill()
	if _duck_tw:
		_duck_tw.kill()
	var old := _music
	_music = _music_old
	_music_old = old
	_music.stream = load(path)
	_make_loop(_music.stream)
	_music_db = volume_db
	_music_name = music_name
	_music.volume_db = volume_db - (30.0 if fade > 0.0 and old.playing else 0.0)
	_music.play()
	if old.playing:
		_music_tw = create_tween().set_parallel(true).set_ignore_time_scale(true)
		_music_tw.tween_property(old, "volume_db", -60.0, maxf(fade, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_music_tw.tween_property(_music, "volume_db", volume_db, maxf(fade, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_music_tw.chain().tween_callback(old.stop)


## Music loops are Ogg Vorbis (looped in their .import); older builds used WAV.
func music_path(music_name: String) -> String:
	for ext in ["ogg", "wav"]:
		var p := "res://assets/audio/%s.%s" % [music_name, ext]
		if ResourceLoader.exists(p):
			return p
	return ""


func _make_loop(s: AudioStream) -> void:
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
		return
	# The looping files are imported with loop_mode = Forward. This is a safety net in
	# case an import lost that flag: loop over the whole clip, counted in frames
	# (data.size() is in bytes and is compressed, so it can't be used here).
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(round(w.get_length() * w.mix_rate))


func _on_music_finished(p: AudioStreamPlayer) -> void:
	# A looped stream never finishes; if the current one ever does, start it again.
	if p == _music and _music_name != "":
		_music.play()


## Fade the music out. After a race finish (the only place the race theme is
## stopped) a gentle results loop follows once the finish fanfare has rung out.
func stop_music(fade := 0.7) -> void:
	var was := _music_name
	_music_name = ""
	if _music_tw:
		_music_tw.kill()
	if _duck_tw:
		_duck_tw.kill()
	if fade <= 0.0 or not _music.playing:
		_music.stop()
	else:
		var m := _music
		_music_tw = create_tween().set_ignore_time_scale(true)
		_music_tw.tween_property(m, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_music_tw.tween_callback(m.stop)
	if was.begins_with("music_race"):
		get_tree().create_timer(3.8, true, false, true).timeout.connect(func() -> void:
			if _music_name == "" and get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("race.tscn"):
				play_music("music_results", -8.0, 1.5))


# ---------------------------------------------------------------- scenes

func _setup_fx() -> void:
	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 120
	add_child(_fx_layer)
	_fx = MenuTransition.new()
	_fx_layer.add_child(_fx)


func is_transitioning() -> bool:
	return _fx != null and _fx.is_busy()


## Wipe the screen, run mid (usually a scene change), wait for the new scene to
## finish building, keep the cover up for at least hold seconds, then wipe it away.
func transition(mid: Callable, card: Dictionary = {}, hold := 0.0) -> void:
	if _fx.is_busy():
		return
	await _fx.play_cover(card)
	var old := get_tree().current_scene
	var t0 := Time.get_ticks_msec()
	mid.call()
	for i in 600:
		await get_tree().process_frame
		var cs := get_tree().current_scene
		if cs != null and cs != old and cs.get("state") != "loading":
			break
	await get_tree().process_frame
	var left := hold - (Time.get_ticks_msec() - t0) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left, true, false, true).timeout
	await _fx.play_uncover()


## The "get ready" card for the race about to load.
func race_card() -> Dictionary:
	var m: String = MODE_NAMES.get(mode, "Single Race")
	if mode == "gp":
		m = "%s  ·  RACE %d OF %d" % [cup_name().to_upper(), cup_race + 1, cup_size()]
	elif mode == "duel":
		m = "DUEL   /   VS %s   /   %d LAP%s" % [str(CHARACTERS[valid_opponent()].name).to_upper(), laps, "" if laps == 1 else "S"]
	elif mode == "sprint":
		m = "LAST DASH   /   START IN EIGHTH   /   1 LAP"
	elif is_free_drive():
		m = "FREE DRIVE  ·  FIND THE 12 STARS"
	elif is_rally():
		m = "ELIMINATION  ·  %s  ·  %d KARTS  ·  %d LAPS" % [SPEED_CLASSES[speed_class]["name"].to_upper(), RALLY_FIELD, ELIMINATION_LAPS]
	else:
		m = "%s  ·  %s  ·  %d LAP%s" % [m.to_upper(), SPEED_CLASSES[speed_class]["name"].to_upper(), laps, "" if laps == 1 else "S"]
	return {"track": track_index, "title": TRACK_NAMES[track_index], "mode": m}


func preview_card(on: bool) -> void:
	if on:
		_fx.show_now(race_card())
	else:
		_fx.hide_now()


func start_race(preview_elapsed := -1.) -> void:
	# Direct launches and saved Free Drive selections must obey the same rules as the picker.
	if fixed_course() >= 0:
		track_index = fixed_course()
	elif track_index == FREE_DRIVE_TRACK or track_index == STARWAY_TRACK:
		track_index = 0
	if mode == "duel":
		duel_opponent = valid_opponent()
	get_tree().paused = false
	Engine.time_scale = 1.0
	if autotest or get_tree().current_scene == null:
		get_tree().change_scene_to_file("res://scenes/race.tscn")
		return
	var card := race_card()
	if preview_elapsed >= 0.:
		card.preview_elapsed = preview_elapsed
	transition(func() -> void: get_tree().change_scene_to_file("res://scenes/race.tscn"), card, 1.6)


## Back to the menus. screen: "main" (default), "title", "track", "standings" or "podium".
func go_title(screen := "main") -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	menu_screen = screen
	if autotest or get_tree().current_scene == null:
		get_tree().change_scene_to_file("res://scenes/title.tscn")
		return
	transition(func() -> void: get_tree().change_scene_to_file("res://scenes/title.tscn"))


# ---------------------------------------------------------------- racer + kart choice

## A favourite stores the palette indices, finish and rim design, independently
## of the driver. Signature colours (-1) resolve against the current driver.
const SIGNATURE := [-1, -1, -1, 0, 0]
var favorites := {}


func _load_favorites(cf: ConfigFile) -> void:
	favorites.clear()
	var limits := [PAINTS.size(), PAINTS.size(), PAINTS.size(), Fleet.FINISHES.size(), Fleet.RIMS.size()]
	for ride in CHASSIS:
		var look = cf.get_value("favorites", ride.id, [])
		if not look is Array or look.size() != SIGNATURE.size():
			continue
		var valid := true
		for i in look.size():
			if not look[i] is int or look[i] < SIGNATURE[i] or look[i] >= limits[i]:
				valid = false
				break
		if valid:
			favorites[ride.id] = look


func current_look() -> Array:
	return [kart_paint, kart_trim, kart_rim_color, kart_finish, kart_rim]


func apply_look(look: Array) -> void:
	kart_paint = look[0]
	kart_trim = look[1]
	kart_rim_color = look[2]
	kart_finish = look[3]
	kart_rim = look[4]


func toggle_favorite() -> void:
	var id: String = player_cdata().chassis
	if favorites.get(id, []) == current_look():
		favorites.erase(id)
	else:
		favorites[id] = current_look()
	save_settings()


func reset_vehicle() -> void:
	kart_chassis = ""
	apply_look(SIGNATURE)


## The player's racer with their chosen kart body ("chassis") and paint ("kart").
func player_cdata(ci := -1) -> Dictionary:
	if ci < 0:
		ci = player_character
	var c: Dictionary = CHARACTERS[ci].duplicate()
	c["chassis"] = kart_chassis if kart_chassis != "" else c.get("chassis", c["weight"])
	if kart_paint >= 0 and kart_paint < PAINTS.size():
		c["kart"] = PAINTS[kart_paint]
	if kart_trim >= 0:
		c["trim"] = PAINTS[kart_trim]
	if kart_rim_color >= 0:
		c["rim_color"] = PAINTS[kart_rim_color]
	if kart_rim > 0:
		c["rim"] = Fleet.RIMS[kart_rim]
	c["finish"] = kart_finish
	return c


## Driving stats for a character dict: its weight class, nudged by the kart body.
func kart_stats(c: Dictionary) -> Dictionary:
	var w: String = c.get("weight", "medium")
	var s: Dictionary = WEIGHT_STATS[w].duplicate()
	var ch := Fleet.weight(c.get("chassis", w))
	if ch != w and CHASSIS_MOD.has(ch):
		for k in s:
			s[k] += CHASSIS_MOD[ch][k] - CHASSIS_MOD[w][k]
	return s


## 0..1 values for the menu's stat bars. Handling is shown from weight and
## acceleration (lighter, quicker karts feel nimbler); it is not a separate stat.
func stat_bars(c: Dictionary) -> Array:
	var s := kart_stats(c)
	var sp := remap(s["top"], 0.95, 1.05, 0.2, 1.0)
	var ac := remap(s["accel"], 0.82, 1.22, 0.2, 1.0)
	var wt := remap(s["weight"], 0.6, 1.5, 0.2, 1.0)
	var hd := remap(s["accel"] - s["weight"] * 0.5, 0.2, 0.8, 0.2, 1.0)
	return [clampf(sp, 0.1, 1.0), clampf(ac, 0.1, 1.0), clampf(wt, 0.1, 1.0), clampf(hd, 0.1, 1.0)]


# ---------------------------------------------------------------- Grand Prix

func start_cup(cup := -1) -> void:
	mode = "gp"
	if cup >= 0:
		cup_index = clampi(cup, 0, CUPS.size() - 1)
	cup_race = 0
	cup_points.clear()
	cup_prev.clear()
	cup_last.clear()
	for i in CHARACTERS.size():
		cup_points.append(0)
		cup_prev.append(0)
		cup_last.append(0)
	cup_applied = false
	cup_grid.clear()
	cup_field = [player_character]
	cup_field.append_array(pick_rivals())
	track_index = cup_track(0)


func valid_opponent() -> int:
	if duel_opponent >= 0 and duel_opponent < CHARACTERS.size() and duel_opponent != player_character:
		return duel_opponent
	return (player_character + 1) % CHARACTERS.size()


## Who races beside the player: nobody in Time Trial, the cup's own field in a Grand
## Prix, the selected opponent in Duel, otherwise seven random opponents.
func race_rivals() -> Array[int]:
	if mode == "time_trial":
		return []
	if mode == "duel":
		return [valid_opponent()]
	if mode == "gp" and cup_field.has(player_character):
		var out: Array[int] = []
		for ci in cup_field:
			if ci != player_character:
				out.append(ci)
		return out
	return pick_rivals()


func pick_rivals() -> Array[int]:
	var pool: Array[int] = []
	for i in CHARACTERS.size():
		if i != player_character:
			pool.append(i)
	pool.shuffle()
	return pool.slice(0, RIVALS)


## An AI driver's skill for a grid slot (back of the grid a touch sharper).
func bot_skill(slot: int, per_slot := 0.012) -> float:
	return clampf(float(BOT_LEVELS[bot_level]["skill"]) - 0.06 + slot * per_slot + randf_range(-0.03, 0.03), 0.6, 1.0)


func bot_top(cls_top: float) -> float:
	return cls_top * float(BOT_LEVELS[bot_level]["pace"])


func char_index(char_name: String) -> int:
	for i in CHARACTERS.size():
		if CHARACTERS[i]["name"] == char_name:
			return i
	return -1


## Award cup points for a finished race. rows: [{place, name, ...}] as the results screen gets them.
func cup_apply_results(rows: Array) -> void:
	if mode != "gp" or cup_applied:
		return
	if cup_points.size() != CHARACTERS.size():
		start_cup()
	cup_prev = cup_points.duplicate()
	for i in cup_last.size():
		cup_last[i] = 0
	# Where each racer finished is where they start the next race.
	var by_place := rows.duplicate()
	by_place.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["place"]) < int(b["place"]))
	cup_grid.clear()
	for r in by_place:
		var gi := char_index(str(r.get("char", r["name"])))
		if gi >= 0 and not cup_grid.has(gi) and (cup_field.is_empty() or cup_field.has(gi)):
			cup_grid.append(gi)
	for r in rows:
		var ci := char_index(str(r["name"]))
		var place := int(r["place"])
		if ci >= 0 and place >= 1 and place <= CUP_POINTS.size() and (cup_field.is_empty() or cup_field.has(ci)):
			cup_last[ci] = CUP_POINTS[place - 1]
			cup_points[ci] += CUP_POINTS[place - 1]
	cup_applied = true


func cup_order(points: Array) -> Array:
	var idx: Array = []
	for i in points.size():
		if cup_field.is_empty() or cup_field.has(i):
			idx.append(i)
	idx.sort_custom(func(a: int, b: int) -> bool:
		if points[a] != points[b]:
			return points[a] > points[b]
		if cup_last[a] != cup_last[b]:
			return cup_last[a] > cup_last[b]
		return a < b)
	return idx


func cup_is_last_race() -> bool:
	return cup_race >= cup_size() - 1


func cup_size() -> int:
	return cup_tracks(cup_index).size()


func cup_tracks(cup: int) -> Array:
	return (CUPS[cup]["tracks"] as Array).duplicate()


func cup_name(cup := -1) -> String:
	return CUPS[cup_index if cup < 0 else cup]["name"]


func cup_track(race_no: int) -> int:
	var t: Array = cup_tracks(cup_index)
	return t[clampi(race_no, 0, t.size() - 1)]


func cup_of(track: int) -> int:
	for c in CUPS.size():
		if track in CUPS[c]["tracks"]:
			return c
	return 0


# ---------------------------------------------------------------- tracks

static var _theme_cache := {}

## The definition of track ti: the classic four from Tracks, the rest from the Horizons
## courses (which carry "crossings": jumps, cannons, glides and water).
static func track_def(ti: int) -> Dictionary:
	if ti < CLASSIC_TRACKS:
		return Tracks.get_track(ti)
	if ti == STARWAY_TRACK or ti == FREE_DRIVE_TRACK:
		var sw: Dictionary = load("res://scripts/tracks/starway/route.gd").course(ti == FREE_DRIVE_TRACK)
		sw["starway"] = true
		return sw
	if ti in [32, 33]:
		return preload("res://scripts/tracks/tour/courses.gd").course(ti - 32)
	if ti in [30, 31]:
		return preload("res://scripts/tracks/finale/courses.gd").course(ti - 30)
	var d: Dictionary = TracksExtra.horizons_proposal(ti - CLASSIC_TRACKS)
	if d.is_empty():
		return Tracks.get_track(0)
	return d


## The builder that makes a track's world: Starway's own, the Horizons one for courses
## with crossings, the stock one otherwise.
static func track_builder(d: Dictionary) -> TrackBuilder:
	if d.get("starway", false):
		return load("res://scripts/tracks/starway/builder.gd").new()
	if d.has("crossings"):
		return load("res://scripts/tracks/horizons/builder.gd").new()
	return TrackBuilder.new()


## The look of track ti (sky, fog, grade) without building it.
static func track_theme(ti: int) -> Dictionary:
	if ti < CLASSIC_TRACKS:
		return Themes.get_theme(ti)
	if not _theme_cache.has(ti):
		_theme_cache[ti] = track_def(ti).get("theme", Themes.get_theme(0))
	return _theme_cache[ti]


## Go on to the next cup race (or the trophy podium after the last one).
func cup_next() -> void:
	if cup_is_last_race():
		go_title("podium")
		return
	cup_race += 1
	cup_applied = false
	track_index = cup_track(cup_race)
	start_race()


# ---------------------------------------------------------------- shared look

## Builds the Environment used by both the title screen and races.
func make_environment(sky_mat: Material) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	if sky_mat is ShaderMaterial and sky_mat.shader == preload("res://shaders/sky.gdshader"):
		sky_mat.set_shader_parameter("port",preload("res://assets/tracks/tour/port.webp"))
		sky_mat.set_shader_parameter("cloud_paint",true)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.5)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.72, 0.82, 0.98)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0011
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.14
	# Per-track grade. A race sets the theme's sky colours on sky_mat before calling;
	# the menu stage passes a bare sky and keeps the neutral look above.
	var sm := sky_mat as ShaderMaterial
	if sm and sm.get_shader_parameter("horizon_color") != null:
		var gr: Dictionary = track_theme(track_index).get("grade", {})
		env.tonemap_exposure = gr.get("exposure", 1.0)
		# the world is painted in softer colours now, so the grade adds less saturation
		env.adjustment_saturation = gr.get("sat", 1.06)
		env.adjustment_contrast = gr.get("contrast", 1.08)
		# far terrain takes the sky's colour (aerial perspective), dusty light glows
		# toward the sun; near objects stay crisp because the fog is exponential
		env.fog_aerial_perspective = gr.get("aerial", 0.7)
		env.fog_sun_scatter = gr.get("scatter", 0.3)
		# Clean race grade: no blanket bloom haze (only real highlights glow), and a
		# baked 3D LUT for vibrance, a gentle S-curve and warm-light / cool-shade split tone.
		env.glow_bloom = 0.0
		env.glow_intensity = 0.45
		env.glow_hdr_threshold = 1.2
		env.tonemap_white = gr.get("white", 6.0)
		env.adjustment_color_correction = Themes.grade_lut(gr)
	apply_graphics(env)
	return env


## Soft far-distance blur that gives the scene depth (High and Ultra only).
func make_camera_attributes(far_dist: float, transition: float) -> CameraAttributesPractical:
	var ca := CameraAttributesPractical.new()
	ca.dof_blur_far_enabled = graphics >= 2 and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	ca.dof_blur_far_distance = far_dist
	ca.dof_blur_far_transition = transition
	ca.dof_blur_amount = 0.06
	return ca


func ultra_lighting() -> bool:
	return graphics == 2 and RenderingServer.get_current_rendering_method() == "forward_plus"


func screen_effects() -> bool:
	return ultra_lighting() or (graphics == 1 and not light_gpu() and RenderingServer.get_current_rendering_method() == "forward_plus")


func apply_graphics(env: Environment, sun: DirectionalLight3D = null) -> void:
	# Low = fastest, High = default (smooth on a modern card), Ultra = extras.
	var g := graphics
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	var ultra := ultra_lighting()
	env.ssao_enabled = screen_effects()
	env.ssao_radius = .85
	env.ssao_intensity = 1.25
	env.ssao_power = 1.35
	env.ssao_detail = 0.5
	# a touch of contact darkening in direct sun too (wheels, props on the ground)
	env.ssao_light_affect = 0.12
	env.ssil_enabled = ultra
	env.ssil_radius = 3.0
	env.ssil_intensity = 0.6
	env.ssr_enabled = ultra
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.2
	env.ssr_fade_out = 2.0
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = ultra and sun != null
	var laptop := light_gpu()
	# Laptop path, Low: glow is a chain of full-screen blur passes on the OpenGL renderer.
	env.glow_enabled = not (laptop and g == 0)
	if sun:
		sun.shadow_enabled = sun_shadows
		# PCF on the laptop path. Only Ultra pays for angular contact shadows.
		sun.shadow_blur = 1.1 if g > 0 else 1.
		sun.light_angular_distance = .62 if ultra else 0.
		sun.directional_shadow_blend_splits = ultra
		if ultra:
			# Short near-field scatter. The course grade owns aerial perspective.
			env.volumetric_fog_density = .00085
			env.volumetric_fog_length = 85.
			env.volumetric_fog_albedo = env.fog_light_color
			env.volumetric_fog_anisotropy = .35
			env.volumetric_fog_sky_affect = .0
			env.volumetric_fog_temporal_reprojection_enabled = false
		sun.directional_shadow_max_distance = 70.0 if g == 0 else (120.0 if g == 1 else 180.0)
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if g < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		if laptop:
			# Integrated graphics: shadows only near the karts, and one map on Low.
			sun.directional_shadow_max_distance = 50.0 if g == 0 else 90.0
			if g == 0:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# The shadow map is 4096 square in the project settings. Integrated graphics
	# render and sample a smaller one.
	RenderingServer.directional_shadow_atlas_set_size((1024 if g == 0 else 2048) if laptop else 4096, true)
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = Viewport.MSAA_DISABLED if g == 0 else (Viewport.MSAA_2X if g == 1 else Viewport.MSAA_4X)
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if g == 0 and forward else Viewport.SCREEN_SPACE_AA_DISABLED
		if light_gpu() and g == 1:
			# Laptops: on the OpenGL renderer 2x MSAA more than doubled the frame (723 ms
			# against 339 ms a frame on the software test renderer, Sunset Lagoon at
			# 1280x720). Use FXAA where the renderer supports it.
			vp.msaa_3d = Viewport.MSAA_DISABLED
			if forward:
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		vp.scaling_3d_mode = scaling_mode()
		vp.scaling_3d_scale = base_3d_scale()
		# Switch mesh LODs earlier on integrated graphics (Godot's default is 1 pixel).
		vp.mesh_lod_threshold = (4.0 if g == 0 else 2.0) if laptop else 1.0


## True on the OpenGL (compatibility) renderer, which Godot falls back to when Vulkan
## is missing, and on integrated graphics such as Intel Iris: the laptop path.
func light_gpu() -> bool:
	if _base_m1:
		return true
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return true
	return RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU


## FSR upscaling exists only on Forward+; elsewhere a lower 3D resolution (the Low
## preset and the slow-frame guard) has to use plain bilinear scaling, or it is ignored.
func scaling_mode() -> Viewport.Scaling3DMode:
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		return Viewport.SCALING_3D_MODE_FSR
	return Viewport.SCALING_3D_MODE_BILINEAR


static func is_base_m1(cpu: String, gpu: String) -> bool:
	# Exact matches keep M1 Pro, Max, Ultra and later generations on their own defaults.
	return cpu.strip_edges() == "Apple M1" or gpu.strip_edges() == "Apple M1"


static func m1_scale(preset: int, pixels: Vector2i) -> float:
	# Limit 3D work in backing pixels. The window and CanvasLayer UI stay native.
	if preset == 2:
		return 1.0
	var budget := 1024000.0 if preset == 0 else 1600000.0
	var ceiling := 0.7 if preset == 0 else 0.85
	return clampf(sqrt(budget / maxi(1, pixels.x * pixels.y)), 0.25, ceiling)


func _resize_3d() -> void:
	if height_limit or (_base_m1 and graphics < 2):
		get_window().scaling_3d_scale = base_3d_scale()


func base_3d_scale() -> float:
	var scale := _preset_scale()
	if height_limit:
		var limit := float(HEIGHT_LIMITS[height_limit]) / maxi(1, get_window().size.y)
		scale = minf(scale, maxf(0.25, limit))
	return scale


func _preset_scale() -> float:
	if _base_m1:
		return m1_scale(graphics, get_window().size)
	if graphics == 0:
		return 0.7 if light_gpu() else 0.8
	if graphics == 1 and light_gpu():
		return 0.85
	return 1.0


func minimum_3d_scale() -> float:
	# Never let a slow frame increase resolution on a large Retina display.
	if height_limit or (_base_m1 and graphics < 2):
		return clampf(base_3d_scale() * 0.8, 0.25, 0.6)
	return 0.6


func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	match n % 10:
		1: return "%dst" % n
		2: return "%dnd" % n
		3: return "%drd" % n
	return "%dth" % n


func format_time(t: float) -> String:
	if t <= 0.0:
		return "--:--.---"
	var m := int(t / 60.0)
	var s := fmod(t, 60.0)
	return "%d:%06.3f" % [m, s]
