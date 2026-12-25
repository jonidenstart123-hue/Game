extends RefCounted
## Общие элементы меню.

const DB := preload("res://scripts/weapon_db.gd")
const ACCENT := Color(1.0, 0.62, 0.11)

static func panel(parent: Node, title: String, width: float = 520.0) -> VBoxContainer:
	var root = ColorRect.new()
	root.color = Color(0.06, 0.08, 0.1, 0.9)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(root)
	var scroll = ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center = CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var box = VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	var head = Label.new()
	head.text = title
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 40)
	head.add_theme_color_override("font_color", ACCENT)
	box.add_child(head)
	box.set_meta("root", root)
	return box

static func close(box: VBoxContainer) -> void:
	(box.get_meta("root") as Node).queue_free()

static func button(parent: Node, text: String, callback: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 58)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 23)
	b.pressed.connect(func():
		Sfx.play("ui")
		callback.call())
	parent.add_child(b)
	return b

static func row(parent: Node) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	return h

static func label(parent: Node, text: String) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 22)
	parent.add_child(l)
	return l

static func slider(parent: Node, text: String, key: String, lo: float, hi: float, step: float) -> void:
	var h = row(parent)
	var l = label(h, text)
	l.custom_minimum_size.x = 250
	var s = HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Settings.get_value(key)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.y = 40
	var v = Label.new()
	v.custom_minimum_size.x = 60
	v.text = str(snappedf(s.value, step))
	s.value_changed.connect(func(x: float):
		v.text = str(snappedf(x, step))
		Settings.set_value(key, int(x) if step >= 1.0 and key == "bot_count" else x))
	h.add_child(s)
	h.add_child(v)

static func choice(parent: Node, text: String, key: String, options: Array) -> void:
	var h = row(parent)
	var l = label(h, text)
	l.custom_minimum_size.x = 250
	var b = button(h, str(options[int(Settings.get_value(key))]), func(): pass)
	b.pressed.connect(func():
		var next: int = (int(Settings.get_value(key)) + 1) % options.size()
		Settings.set_value(key, next)
		b.text = str(options[next]))

static func toggle(parent: Node, text: String, key: String) -> void:
	var c = CheckButton.new()
	c.text = text
	c.button_pressed = Settings.get_value(key)
	c.custom_minimum_size.y = 48
	c.add_theme_font_size_override("font_size", 22)
	c.toggled.connect(func(on: bool): Settings.set_value(key, on))
	parent.add_child(c)

## Список всего оружия по разделам.
static func weapon_picker(parent: Node, selected: String, callback: Callable) -> void:
	for category in DB.CATEGORIES:
		label(parent, category)
		var grid = GridContainer.new()
		grid.columns = 3
		parent.add_child(grid)
		for id in DB.ORDER:
			if DB.WEAPONS[id]["cat"] == category:
				var b = button(grid, DB.WEAPONS[id]["title"], callback.bind(id))
				if id == selected:
					b.add_theme_color_override("font_color", ACCENT)
