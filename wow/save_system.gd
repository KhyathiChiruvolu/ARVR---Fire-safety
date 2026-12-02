class_name SaveSystem
extends RefCounted

# Campaign progress on disk (user://progress.cfg): which levels are unlocked and the best result of each.

const PATH := "user://progress.cfg"
const LEVELS: Array = [
	{"id": 0, "title": "Scenario 1  -  High-Rise Office", "scene": "res://main.tscn"},
	{"id": 1, "title": "Scenario 2  -  4th-Floor Apartment", "scene": "res://house.tscn"},
	{"id": 2, "title": "Scenario 3  -  Tech Server Lab", "scene": "res://lab.tscn"},
	{"id": 3, "title": "Scenario 4  -  Chemical Warehouse", "scene": "res://warehouse.tscn"},
]

static func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(PATH)                                  # a missing file just leaves it empty
	return cfg

static func is_unlocked(level_id: int) -> bool:
	if level_id == 0:
		return true
	var cfg := _load()
	if bool(cfg.get_value("levels", "unlocked_%d" % level_id, false)):
		return true
	# Also unlock if the previous level was completed (even if grade was F)
	return cfg.has_section_key("level_%d" % (level_id - 1), "score")

static func best(level_id: int) -> Dictionary:
	var cfg := _load()
	var key := "level_%d" % level_id
	if not cfg.has_section_key(key, "score"):
		return {}
	return {"score": cfg.get_value(key, "score"), "grade": cfg.get_value(key, "grade"), "time": cfg.get_value(key, "time")}

static func next_scene(level_id: int) -> String:
	return LEVELS[level_id + 1].scene if level_id + 1 < LEVELS.size() else ""

## Stores a finished run. Returns {new_best: bool, unlocked: String} ("" when nothing new opened up).
static func record(level_id: int, score: int, grade_letter: String, time_text: String) -> Dictionary:
	var cfg := _load()
	var key := "level_%d" % level_id
	var old_score: int = cfg.get_value(key, "score", -1)
	var new_best := score > old_score
	if new_best:
		cfg.set_value(key, "score", score)
		cfg.set_value(key, "grade", grade_letter)
		cfg.set_value(key, "time", time_text)
	var unlocked := ""
	# Completing the level opens the next level
	if level_id + 1 < LEVELS.size() and not is_unlocked(level_id + 1):
		cfg.set_value("levels", "unlocked_%d" % (level_id + 1), true)
		unlocked = LEVELS[level_id + 1].title
	cfg.save(PATH)
	return {"new_best": new_best, "unlocked": unlocked}

static func save_settings() -> void:
	var cfg := _load()
	cfg.set_value("settings", "sensitivity", GameSettings.mouse_sensitivity)
	cfg.set_value("settings", "volume", GameSettings.volume)
	cfg.set_value("settings", "difficulty", GameSettings.difficulty)
	cfg.save(PATH)

static func load_settings() -> void:
	var cfg := _load()
	GameSettings.mouse_sensitivity = cfg.get_value("settings", "sensitivity", GameSettings.mouse_sensitivity)
	GameSettings.volume = cfg.get_value("settings", "volume", GameSettings.volume)
	GameSettings.difficulty = cfg.get_value("settings", "difficulty", GameSettings.difficulty)
	GameSettings.apply_volume()
