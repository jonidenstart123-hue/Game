extends Node
## Настройки игры. Сохраняются в user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"quality": 1, "shadows": true, "texture_quality": 1, "view_distance": 120.0, "effects": true,
	"sens": 1.0, "sens_ads": 0.6, "button_scale": 1.0, "auto_sprint": false, "left_handed": false,
	"vol_music": 0.5, "vol_sfx": 0.9, "vol_ambient": 0.6,
	"bot_count": 6, "difficulty": 1,
	"rag_damping": 0.8, "rag_impulse": 1.0, "rag_gravity": 1.0, "rag_swing": 1.0,
}
const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое", "Ультра"]

var values: Dictionary = DEFAULTS.duplicate()
var button_positions: Dictionary = {}

func _ready() -> void:
	load_file()
	apply()

func get_value(key: String):
	return values.get(key, DEFAULTS.get(key))

func set_value(key: String, value) -> void:
	values[key] = value
	if key == "quality":
		var q: int = value
		values["shadows"] = q >= 1
		values["texture_quality"] = mini(q, 2)
		values["view_distance"] = [70.0, 120.0, 180.0, 260.0][q]
		values["effects"] = q >= 1
	save_file()
	apply()
	changed.emit()

func apply() -> void:
	var vp = get_viewport()
	var q: int = get_value("quality")
	vp.scaling_3d_scale = [0.6, 0.8, 1.0, 1.0][q]
	vp.msaa_3d = Viewport.MSAA_4X if q == 3 else (Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED)
	vp.texture_mipmap_bias = [1.5, 0.0, -0.3][int(get_value("texture_quality"))]
	for pair in [["Music", "vol_music"], ["SFX", "vol_sfx"], ["Ambient", "vol_ambient"]]:
		var idx = AudioServer.get_bus_index(pair[0])
		if idx == -1:
			AudioServer.add_bus()
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, pair[0])
		var v: float = get_value(pair[1])
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))

func save_file() -> void:
	var cfg = ConfigFile.new()
	for k in values:
		cfg.set_value("settings", k, values[k])
	for k in button_positions:
		cfg.set_value("buttons", k, button_positions[k])
	cfg.save(PATH)

func load_file() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in DEFAULTS:
		values[k] = cfg.get_value("settings", k, DEFAULTS[k])
	if cfg.has_section("buttons"):
		for k in cfg.get_section_keys("buttons"):
			button_positions[k] = cfg.get_value("buttons", k)

func reset_buttons() -> void:
	button_positions.clear()
	save_file()
