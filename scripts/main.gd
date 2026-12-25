extends Node
## Главное меню и переключение между меню и боем.

const Game := preload("res://scripts/game.gd")
const Hud := preload("res://scripts/hud.gd")
const UI := preload("res://scripts/ui.gd")
const DB := preload("res://scripts/weapon_db.gd")
const MapBuilder := preload("res://scripts/map_builder.gd")

var game: Node3D
var _menu: CanvasLayer
var _box: VBoxContainer
var _weapon = "ak47"

func _ready() -> void:
	get_tree().quit_on_go_back = false
	_menu = CanvasLayer.new()
	add_child(_menu)
	show_main()

func _page(title: String) -> void:
	if _box != null and is_instance_valid(_box):
		UI.close(_box)
	_box = UI.panel(_menu, title)
	if not _menu.has_node("Music"):
		var music = Node.new()
		music.name = "Music"
		_menu.add_child(music)
		Sfx.make_loop("music", "Music", music)

func show_main() -> void:
	_page("TACTICAL STRIKE")
	UI.button(_box, "Играть", show_play)
	UI.button(_box, "Тренировка", show_training)
	UI.button(_box, "Настройки", show_settings)
	UI.button(_box, "Выход", func(): get_tree().quit())
	var credits = UI.label(_box, "Боец и винтовка: «S.W.A.T. Operator», Mateusz Woliński,\nsketchfab.com/jeandiz, CC BY 4.0. Модель изменена.\nGlock 18: d1n4r. USP S: UnitedPechoraRecords, CC BY 4.0.")
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credits.add_theme_font_size_override("font_size", 15)

func show_play() -> void:
	_page("Выбор карты")
	UI.choice(_box, "Сложность", "difficulty", ["Лёгкий", "Средний", "Сложный"])
	UI.slider(_box, "Количество ботов", "bot_count", 1, 12, 1)
	for id in MapBuilder.MAPS:
		var map_id: String = id
		UI.button(_box, MapBuilder.MAPS[map_id], func(): start(map_id, false))
	UI.button(_box, "Назад", show_main)

func show_training() -> void:
	_page("Тренировка")
	UI.button(_box, "Начать с: " + str(DB.WEAPONS[_weapon]["title"]), func(): start("training", true))
	UI.label(_box, "Выберите оружие")
	UI.weapon_picker(_box, _weapon, func(id: String):
		_weapon = id
		show_training())
	UI.button(_box, "Назад", show_main)

func show_settings() -> void:
	_page("Настройки")
	UI.label(_box, "Графика")
	UI.choice(_box, "Качество", "quality", Settings.QUALITY_NAMES)
	UI.toggle(_box, "Тени", "shadows")
	UI.choice(_box, "Качество текстур", "texture_quality", ["Низкое", "Среднее", "Высокое"])
	UI.slider(_box, "Дальность прорисовки", "view_distance", 50, 260, 10)
	UI.toggle(_box, "Эффекты крови", "effects")
	UI.label(_box, "Управление")
	UI.slider(_box, "Чувствительность камеры", "sens", 0.2, 3.0, 0.1)
	UI.slider(_box, "Чувствительность прицела", "sens_ads", 0.1, 2.0, 0.1)
	UI.slider(_box, "Размер кнопок", "button_scale", 0.6, 1.6, 0.1)
	UI.toggle(_box, "Авто-бег (джойстик до упора)", "auto_sprint")
	UI.toggle(_box, "Для левшей", "left_handed")
	UI.button(_box, "Расположение кнопок", edit_layout)
	UI.button(_box, "Сбросить расположение", func(): Settings.reset_buttons())
	UI.label(_box, "Звук")
	UI.slider(_box, "Музыка", "vol_music", 0.0, 1.0, 0.05)
	UI.slider(_box, "Эффекты", "vol_sfx", 0.0, 1.0, 0.05)
	UI.slider(_box, "Окружение", "vol_ambient", 0.0, 1.0, 0.05)
	UI.button(_box, "Назад", show_main)

func edit_layout() -> void:
	_menu.visible = false
	var layer = CanvasLayer.new()
	add_child(layer)
	var bg = ColorRect.new()
	bg.color = Color(0.12, 0.15, 0.18)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var hud = Hud.new()
	hud.edit_mode = true
	layer.add_child(hud)
	var done = UI.button(layer, "Готово", func():
		layer.queue_free()
		_menu.visible = true)
	done.position = Vector2(30, 30)
	done.custom_minimum_size = Vector2(200, 60)

func start(map_id: String, training: bool) -> void:
	_menu.visible = false
	if _menu.has_node("Music"):
		var music = _menu.get_node("Music")
		_menu.remove_child(music)
		music.queue_free()
	game = Game.new()
	game.map_id = map_id
	game.training = training
	game.start_weapon = _weapon
	add_child(game)
	game.exit_requested.connect(stop)

func stop() -> void:
	get_tree().paused = false
	game.queue_free()
	game = null
	_menu.visible = true
	show_main()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and game == null and _menu != null:
		show_main()
