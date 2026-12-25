extends Control
## Сенсорный интерфейс: джойстик, обзор, кнопки, здоровье. Умеет режим расстановки кнопок.

const DB := preload("res://scripts/weapon_db.gd")

# id: [подпись, позиция (доля от правого-нижнего угла в пикселях 1280x720), радиус]
const BUTTONS := {
	"fire": ["ОГОНЬ", Vector2(-150, -200), 66.0],
	"aim": ["ПРИЦЕЛ", Vector2(-90, -350), 46.0],
	"jump": ["ПРЫЖОК", Vector2(-80, -80), 48.0],
	"crouch": ["ПРИСЕСТЬ", Vector2(-205, -70), 46.0],
	"reload": ["ЗАРЯД", Vector2(-300, -150), 42.0],
	"weapon": ["ОРУЖИЕ", Vector2(-330, -60), 40.0],
	"sprint": ["БЕГ", Vector2(-280, -270), 40.0],
	"inspect": ["ОСМОТР", Vector2(-210, -390), 34.0],
	"med": ["МЕД", Vector2(-430, -60), 40.0],
	"fire2": ["ОГОНЬ", Vector2(-1190, -360), 40.0],
	"view": ["ВИД", Vector2(-200, -670), 32.0],
	"pause": ["МЕНЮ", Vector2(-50, -670), 34.0],
	"test": ["ТЕСТЫ", Vector2(-125, -670), 34.0],
}
const HOLD := ["fire", "fire2"]

signal action(id)

var game: Node
var player: Node
var edit_mode = false
var blocked = false

var _touches: Dictionary = {}
var _joy_origin = Vector2.ZERO
var _joy_pos = Vector2.ZERO
var _joy_index = -1
var _message = ""
var _message_time = 0.0
var _marker_time = 0.0
var _marker_color = Color.WHITE
var _drag_id = ""
var _sprint_on = false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func button_center(id: String) -> Vector2:
	var p: Vector2
	if Settings.button_positions.has(id):
		p = (Settings.button_positions[id] as Vector2) * size
	else:
		p = size + (BUTTONS[id][1] as Vector2)
		if id == "fire2":
			p = Vector2(90, size.y - 360)
		if Settings.get_value("left_handed") and not id in ["view", "pause", "test"]:
			p.x = size.x - p.x
	return p

func button_radius(id: String) -> float:
	return float(BUTTONS[id][2]) * float(Settings.get_value("button_scale"))

func message(text: String) -> void:
	_message = text
	_message_time = 2.5

func hit_marker(part: String, killed: bool) -> void:
	_marker_time = 0.3
	_marker_color = Color.RED if killed else (Color.ORANGE if part == "head" else Color.WHITE)
	var names = {"head": "голова", "torso": "туловище", "l_arm": "левая рука", "r_arm": "правая рука",
		"l_leg": "левая нога", "r_leg": "правая нога"}
	message(("Убит: " if killed else "Попадание: ") + str(names[part]))

func _button_at(pos: Vector2) -> String:
	for id in BUTTONS:
		if id == "test" and not edit_mode and game != null and not game.training:
			continue
		if pos.distance_to(button_center(id)) <= button_radius(id) * 1.1:
			return id
	return ""

func release_all() -> void:
	_touches.clear()
	_joy_index = -1
	if player != null and is_instance_valid(player):
		player.input_move = Vector2.ZERO
		player.input_fire = false

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or blocked:
		return
	if event is InputEventScreenTouch:
		var pos: Vector2 = make_input_local(event).position
		if event.pressed:
			_press(event.index, pos)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		var local: InputEventScreenDrag = make_input_local(event)
		_drag(event.index, local.position, local.relative)
	elif event is InputEventKey and not event.echo and player != null:
		_key(event)

func _press(index: int, pos: Vector2) -> void:
	var id = _button_at(pos)
	if edit_mode:
		_drag_id = id
		return
	if player == null:
		return
	if id != "":
		_touches[index] = id
		_activate(id)
		return
	var left_side = pos.x < size.x * 0.45
	if Settings.get_value("left_handed"):
		left_side = pos.x > size.x * 0.55
	if left_side and _joy_index == -1:
		_joy_index = index
		_joy_origin = pos
		_joy_pos = pos
		_touches[index] = "joy"
	else:
		_touches[index] = "look"

func _activate(id: String) -> void:
	match id:
		"fire", "fire2": player.input_fire = true
		"aim": player.input_aim = not player.input_aim
		"jump":
			player.input_crouch = false
			player.jump()
		"crouch": player.input_crouch = not player.input_crouch
		"sprint": _sprint_on = not _sprint_on
		"reload": player.reload()
		"weapon": player.next_weapon()
		"inspect": player.inspect()
		"view": player.set_view(not player.third_person)
		_:
			release_all()
			action.emit(id)

func _release(index: int) -> void:
	if edit_mode:
		if _drag_id != "":
			Settings.save_file()
		_drag_id = ""
		return
	var id: String = _touches.get(index, "")
	_touches.erase(index)
	if player == null:
		return
	if id == "joy":
		_joy_index = -1
		player.input_move = Vector2.ZERO
	elif id in HOLD:
		player.input_fire = false

func _drag(index: int, pos: Vector2, relative: Vector2) -> void:
	if edit_mode:
		if _drag_id != "":
			Settings.button_positions[_drag_id] = (pos / size).clamp(Vector2.ZERO, Vector2.ONE)
		return
	if player == null:
		return
	var id: String = _touches.get(index, "")
	if id == "joy":
		_joy_pos = pos
		player.input_move = ((pos - _joy_origin) / 90.0).limit_length(1.0)
	elif id == "look" or id in HOLD:
		# Во время стрельбы тем же пальцем можно доводить прицел.
		player.look(relative)

func _key(event: InputEventKey) -> void:
	var down = event.pressed
	var move = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	player.input_move = move.limit_length(1.0)
	if event.physical_keycode == KEY_F:
		player.input_fire = down
	if not down:
		return
	var map = {KEY_SPACE: "jump", KEY_C: "crouch", KEY_R: "reload", KEY_Q: "weapon", KEY_E: "inspect",
		KEY_V: "view", KEY_X: "aim", KEY_SHIFT: "sprint", KEY_H: "med", KEY_ESCAPE: "pause", KEY_T: "test"}
	if map.has(event.physical_keycode):
		_activate(map[event.physical_keycode])

func _process(delta: float) -> void:
	_message_time -= delta
	_marker_time -= delta
	if player != null and is_instance_valid(player):
		player.input_sprint = _sprint_on or (Settings.get_value("auto_sprint") and player.input_move.length() > 0.95)
		if Input.is_physical_key_pressed(KEY_LEFT):
			player.look(Vector2(-500, 0) * delta)
		if Input.is_physical_key_pressed(KEY_RIGHT):
			player.look(Vector2(500, 0) * delta)
	queue_redraw()

func _text(pos: Vector2, text: String, font_size: int, color: Color = Color.WHITE, centered: bool = false) -> void:
	var font = get_theme_default_font()
	if centered:
		var w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		pos.x -= w * 0.5
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.7))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	for id in BUTTONS:
		if id == "test" and not edit_mode and game != null and not game.training:
			continue
		var c = button_center(id)
		var r = button_radius(id)
		var on = _touches.values().has(id)
		if player != null and is_instance_valid(player):
			on = on or (id == "aim" and player.input_aim) or (id == "crouch" and player.input_crouch) \
				or (id == "sprint" and _sprint_on)
		draw_circle(c, r, Color(1.0, 0.62, 0.11, 0.55) if on else Color(0, 0, 0, 0.32))
		draw_arc(c, r, 0, TAU, 32, Color(1, 1, 1, 0.55), 2.0)
		_text(c + Vector2(0, 6), BUTTONS[id][0], int(clampf(r * 0.34, 11, 20)), Color.WHITE, true)
	if edit_mode:
		_text(Vector2(size.x * 0.5, 140), "Перетащите кнопки пальцем", 28, Color.YELLOW, true)
		return
	if player == null or not is_instance_valid(player):
		return
	if _joy_index != -1:
		draw_arc(_joy_origin, 90, 0, TAU, 32, Color(1, 1, 1, 0.4), 3.0)
		draw_circle(_joy_origin + (_joy_pos - _joy_origin).limit_length(90), 32, Color(1, 1, 1, 0.45))
	if player.scoped():
		var c = size * 0.5
		var r = size.y * 0.46
		draw_arc(c, r + size.x * 0.5, 0, TAU, 72, Color.BLACK, size.x)
		draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color.BLACK, 1.5)
		draw_line(c - Vector2(0, r), c + Vector2(0, r), Color.BLACK, 1.5)
	_draw_health()
	_draw_weapon()
	var mid = size * 0.5
	if player.scoped():
		pass
	elif not player.input_aim or player.third_person:
		var gap = 6.0 + float(DB.WEAPONS[player.weapon]["spread_hip"]) * 3.0 * player.body.spread_factor() \
			+ player.velocity.length() * 2.0
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(mid + d * gap, mid + d * (gap + 10), Color(0.2, 1.0, 0.4, 0.95), 2.0)
	else:
		draw_circle(mid, 2.5, Color(1, 0.2, 0.2))
	if _marker_time > 0.0:
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(mid + d * 8, mid + d * 18, _marker_color, 3.0)
	if _message_time > 0.0:
		_text(Vector2(mid.x, size.y * 0.24), _message, 24, Color.WHITE, true)
	if player.heal_left > 0.0:
		var total: float = player.body.MEDICINE[player.heal_item]["time"]
		draw_rect(Rect2(mid.x - 120, mid.y + 70, 240, 12), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(mid.x - 120, mid.y + 70, 240 * (1.0 - player.heal_left / total), 12), Color(0.3, 0.9, 0.4))
		_text(Vector2(mid.x, mid.y + 110), "Лечение: " + str(player.body.MEDICINE[player.heal_item]["title"]), 20, Color.WHITE, true)
	var pain = clampf(player.shake * 0.5 + (40.0 - player.body.health) / 100.0, 0.0, 0.55)
	if pain > 0.0:
		for i in 6:
			draw_rect(Rect2(Vector2.ONE * i * 14, size - Vector2.ONE * i * 28), Color(0.7, 0, 0, pain * (1.0 - i / 6.0)), false, 14.0)

func _limb_color(v: float) -> Color:
	if v <= 0.0:
		return Color(0.25, 0.0, 0.0)
	return Color(0.9, 0.15, 0.1).lerp(Color(0.75, 0.85, 0.8), v / 100.0)

func _draw_health() -> void:
	var o = Vector2(24, 24)
	var p: Dictionary = player.body.parts
	draw_rect(Rect2(o + Vector2(24, 0), Vector2(22, 22)), _limb_color(p["head"]))
	draw_rect(Rect2(o + Vector2(18, 25), Vector2(34, 46)), _limb_color(p["torso"]))
	# Персонаж показан со спины: левые конечности слева.
	draw_rect(Rect2(o + Vector2(4, 25), Vector2(11, 46)), _limb_color(p["l_arm"]))
	draw_rect(Rect2(o + Vector2(55, 25), Vector2(11, 46)), _limb_color(p["r_arm"]))
	draw_rect(Rect2(o + Vector2(20, 74), Vector2(13, 50)), _limb_color(p["l_leg"]))
	draw_rect(Rect2(o + Vector2(37, 74), Vector2(13, 50)), _limb_color(p["r_leg"]))
	_text(o + Vector2(82, 26), "%d HP" % ceili(player.body.health), 28)
	draw_rect(Rect2(o + Vector2(82, 36), Vector2(200, 10)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(o + Vector2(82, 36), Vector2(2.0 * player.body.health, 10)), Color(0.85, 0.2, 0.2))
	if player.body.bleeding > 0.05:
		var blink = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 130.0)
		_text(o + Vector2(82, 76), "КРОВОТЕЧЕНИЕ %.1f/с" % player.body.bleeding, 20, Color(1, 0.2, 0.2, blink))
	if game != null:
		_text(Vector2(size.x * 0.5, 34), "Уничтожено: %d" % game.kills, 20, Color.WHITE, true)

func _draw_weapon() -> void:
	var w: Dictionary = DB.WEAPONS[player.weapon]
	var pos = Vector2(size.x * 0.5 - 90, size.y - 26)
	var label: String = w["title"]
	if not w["melee"]:
		label += "   %d / %d" % [player.ammo[player.weapon], player.reserve[player.weapon]]
	if player.reload_left > 0.0:
		label += "   перезарядка…"
	_text(pos, label, 24)
