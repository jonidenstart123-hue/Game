extends Node3D
## Один бой: карта, игрок, боты, интерфейс, меню паузы и тестов.

signal exit_requested

const MapBuilder := preload("res://scripts/map_builder.gd")
const Player := preload("res://scripts/player.gd")
const Bot := preload("res://scripts/bot.gd")
const Fx := preload("res://scripts/fx.gd")
const Hud := preload("res://scripts/hud.gd")
const UI := preload("res://scripts/ui.gd")
const DB := preload("res://scripts/weapon_db.gd")
const BodyState := preload("res://scripts/body_state.gd")

var map_id = "training"
var training = true
var start_weapon = "ak47"

var map: Node3D
var player: CharacterBody3D
var bots: Array = []
var fx: Node3D
var hud: Control
var god_mode = false
var kills = 0

var _ui: CanvasLayer
var _overlay: VBoxContainer

func _ready() -> void:
	map = MapBuilder.new()
	add_child(map)
	map.build(map_id)
	fx = Fx.new()
	add_child(fx)
	_ui = CanvasLayer.new()
	add_child(_ui)
	hud = Hud.new()
	hud.game = self
	_ui.add_child(hud)
	hud.action.connect(_on_action)
	Sfx.make_loop("ambient", "Ambient", self)
	_spawn_player()
	_spawn_wave()

func message(text: String) -> void:
	hud.message(text)

func _spawn_player() -> void:
	player = Player.new()
	player.game = self
	player.weapon = start_weapon
	player.position = map.player_spawn
	add_child(player)
	player.died.connect(_on_player_died)
	hud.player = player
	hud.release_all()

func spawn_bot(mode: String, pos: Vector3) -> CharacterBody3D:
	var bot = Bot.new()
	bot.game = self
	bot.mode = mode
	bot.position = pos
	add_child(bot)
	bot.died.connect(_on_bot_died)
	bots.append(bot)
	return bot

func _spawn_wave() -> void:
	var spawns: Array = map.bot_spawns.duplicate()
	if training:
		for i in spawns.size():
			spawn_bot("static" if i != 2 else "patrol", spawns[i])
		return
	spawns.shuffle()
	var modes = ["shooter", "cover", "shooter", "patrol", "react"]
	for i in int(Settings.get_value("bot_count")):
		var p: Vector3 = spawns[i % spawns.size()]
		spawn_bot(modes[i % modes.size()], p + Vector3((i / spawns.size()) * 1.2, 0, 0))

func _on_bot_died(bot: Node) -> void:
	kills += 1
	var home: Vector3 = bot.home
	var mode: String = bot.mode
	await get_tree().create_timer(10.0, false).timeout
	if is_instance_valid(bot):
		bots.erase(bot)
		bot.queue_free()
		spawn_bot(mode, home)

func _on_player_died() -> void:
	hud.release_all()
	await get_tree().create_timer(2.5, false).timeout
	_close_overlay()
	_open("Вы погибли", false)
	UI.button(_overlay, "Возродиться", func():
		_close_overlay()
		player.queue_free()
		_spawn_player())
	UI.button(_overlay, "В главное меню", func(): exit_requested.emit())

func _open(title: String, pause: bool = true) -> void:
	_close_overlay()
	hud.release_all()
	hud.blocked = true
	get_tree().paused = pause
	_overlay = UI.panel(_ui, title, 640.0)
	(_overlay.get_meta("root") as Node).process_mode = Node.PROCESS_MODE_ALWAYS

func _close_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		UI.close(_overlay)
	_overlay = null
	hud.blocked = false
	get_tree().paused = false

func _on_action(id: String) -> void:
	match id:
		"pause": _pause_menu()
		"med": _med_menu()
		"test":
			if training:
				_test_menu()

func _weapon_menu() -> void:
	_open("Оружие")
	UI.button(_overlay, "Закрыть", _close_overlay)
	UI.weapon_picker(_overlay, player.weapon, func(id: String):
		_close_overlay()
		player.set_weapon(id))

func _pause_menu() -> void:
	_open("Пауза")
	UI.button(_overlay, "Продолжить", _close_overlay)
	UI.button(_overlay, "Оружие", _weapon_menu)
	UI.button(_overlay, "В главное меню", func(): exit_requested.emit())

func _med_menu() -> void:
	if player.dead:
		return
	_open("Медицина", false)
	var info = {"bandage": "останавливает кровь, +10 HP", "tourniquet": "быстро останавливает кровь",
		"medkit": "+50 HP, лечит конечности", "kit": "полное восстановление"}
	for id in BodyState.MEDICINE:
		var item: String = id
		var b = UI.button(_overlay, "%s ×%d — %s" % [BodyState.MEDICINE[item]["title"], player.body.items[item], info[item]], func():
			_close_overlay()
			player.start_heal(item))
		b.disabled = int(player.body.items[item]) <= 0
	UI.button(_overlay, "Закрыть", _close_overlay)

func nearest_bot() -> Node:
	var best: Node = null
	var best_d = INF
	for b in bots:
		if is_instance_valid(b) and not b.dead:
			var d: float = b.global_position.distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = b
	return best

func _front(distance: float) -> Vector3:
	return player.global_position + Basis(Vector3.UP, player.yaw) * Vector3(0, 0.1, -distance)

func _act(callback: Callable) -> Callable:
	return func():
		_close_overlay()
		callback.call()

func _test_menu() -> void:
	_open("Меню тестирования")
	UI.button(_overlay, "Закрыть", _close_overlay)
	UI.button(_overlay, "Выбрать оружие", _weapon_menu)
	UI.button(_overlay, "Пополнить патроны и медикаменты", _act(func():
		player.reset_ammo()
		player.body.items = {"bandage": 4, "tourniquet": 2, "medkit": 2, "kit": 1}))
	UI.label(_overlay, "Добавить бота перед собой")
	r = UI.row(_overlay)
	for m in [["static", "Мишень"], ["patrol", "Ходит"], ["react", "Следит"], ["shooter", "Стреляет"], ["cover", "Укрытия"]]:
		var mode: String = m[0]
		UI.button(r, m[1], _act(func(): spawn_bot(mode, _front(6.0))))
	r = UI.row(_overlay)
	UI.button(r, "Убрать всех ботов", _act(func():
		for b in bots:
			if is_instance_valid(b):
				b.queue_free()
		bots.clear()))
	UI.button(r, "Ragdoll ближайшего", _act(func():
		var b = nearest_bot()
		if b != null:
			b.die(Basis(Vector3.UP, player.yaw) * Vector3(0, 0.3, -1), "torso", 30.0)))
	UI.label(_overlay, "Ранить себя")
	r = UI.row(_overlay)
	for part in BodyState.PARTS:
		var p: String = part
		UI.button(r, BodyState.TITLES[p].replace(" ", "\n"), _act(func(): player.body.damage(p, 30.0)))
	r = UI.row(_overlay)
	UI.button(r, "Вылечить полностью", _act(func(): player.body.reset()))
	UI.button(r, "Бессмертие: " + ("вкл" if god_mode else "выкл"), _act(func(): god_mode = not god_mode))
	UI.label(_overlay, "Физика")
	r = UI.row(_overlay)
	UI.button(r, "Ящик", _act(func(): map.prop("crate", _front(2.5) + Vector3.UP)))
	UI.button(r, "Бочка", _act(func(): map.prop("barrel", _front(2.5) + Vector3.UP)))
	UI.slider(_overlay, "Ragdoll: затухание", "rag_damping", 0.0, 2.0, 0.1)
	UI.slider(_overlay, "Ragdoll: импульс", "rag_impulse", 0.0, 4.0, 0.1)
	UI.slider(_overlay, "Ragdoll: гравитация", "rag_gravity", 0.1, 2.0, 0.1)
	UI.slider(_overlay, "Ragdoll: гибкость суставов", "rag_swing", 0.2, 1.5, 0.1)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and hud != null:
		if _overlay == null:
			_pause_menu()
		elif player != null and not player.dead:
			_close_overlay()

func _exit_tree() -> void:
	get_tree().paused = false
