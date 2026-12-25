extends RefCounted
## Модели оружия: GLB (assets/models/<id>.glb), иначе простая сборная модель.
## Начало координат у рукояти, ствол смотрит в -Z.

const DB := preload("res://scripts/weapon_db.gd")
# Поворот импортированных моделей, чтобы ствол смотрел вперёд (-Z).
const ROTATION := {"m4a1s": Vector3(0, 90, 0), "pistol": Vector3(0, 180, 0), "usp": Vector3.ZERO}

## lite: упрощённая модель для оружия в руках ботов и в виде от третьего лица.
static func build(id: String, lite: bool = false) -> Node3D:
	var root = Node3D.new()
	var path = "res://assets/models/%s.glb" % id
	if lite and ResourceLoader.exists("res://assets/models/%s_lite.glb" % id):
		path = "res://assets/models/%s_lite.glb" % id
	var length: float = DB.WEAPONS[id]["length"]
	if ResourceLoader.exists(path):
		var model: Node3D = (load(path) as PackedScene).instantiate()
		var meshes = model.find_children("*", "MeshInstance3D", true, false)
		var bounds = AABB()
		var first = true
		for mi in meshes:
			var xf = (mi as MeshInstance3D).transform
			var parent = mi.get_parent()
			while parent != model:
				xf = parent.transform * xf
				parent = parent.get_parent()
			var box: AABB = xf * (mi as MeshInstance3D).get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		var longest = maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		if longest > 0.001:
			var pivot = Node3D.new()
			pivot.scale = Vector3.ONE * (length / longest)
			pivot.rotation_degrees = ROTATION.get(id, Vector3.ZERO)
			model.position = -bounds.get_center()
			pivot.add_child(model)
			pivot.position.z = -length * 0.25
			root.add_child(pivot)
			if id == "m4a1s":
				_tube(root, Vector3(0, 0.03, -length * 0.75 - 0.08), 0.022, 0.17, Color(0.08, 0.08, 0.09))
			return root
		model.free()
	_procedural(root, DB.WEAPONS[id])
	return root

const COLORS := {"dark": Color(0.11, 0.12, 0.13), "steel": Color(0.45, 0.46, 0.48), "tan": Color(0.55, 0.45, 0.3),
	"wood": Color(0.45, 0.22, 0.08), "olive": Color(0.22, 0.27, 0.15), "yellow": Color(0.8, 0.65, 0.05)}

## Простые модели из блоков: ствол, корпус, магазин и приклад по параметрам оружия.
static func _procedural(root: Node3D, w: Dictionary) -> void:
	var main: Color = COLORS[w["color"]]
	var steel = Color(0.12, 0.13, 0.14)
	var grip = main if w["color"] == "wood" else Color(0.13, 0.12, 0.11)
	var shape: String = w["shape"]
	var length: float = w["length"]
	match shape:
		"knife":
			_box(root, Vector3(0, 0, 0.03), Vector3(0.028, 0.035, 0.12), grip)
			_box(root, Vector3(0, 0, -0.035), Vector3(0.02, 0.07, 0.012), steel)
			_box(root, Vector3(0, 0, -0.14), Vector3(0.008, 0.038, 0.2), main)
		"pistol", "revolver", "zeus":
			for x in ([0.0, -0.28] if w["dual"] else [0.0]):
				_box(root, Vector3(x, 0.035, 0.02 - length * 0.45), Vector3(0.034, 0.05, length), main)
				_box(root, Vector3(x, -0.035, 0.0), Vector3(0.032, 0.11, 0.055), grip)
				_box(root, Vector3(x, 0.066, 0.0), Vector3(0.012, 0.012, 0.012), steel)
				if shape == "revolver":
					_tube(root, Vector3(x, 0.025, -0.07), 0.033, 0.06, steel)
				if w["mag_shape"] == "box":
					_box(root, Vector3(x, -0.05, -0.09), Vector3(0.026, 0.12, 0.03), steel)
				if w["silencer"]:
					_tube(root, Vector3(x, 0.035, -length - 0.05), 0.02, 0.14, steel)
		_:
			var back = 0.12 if shape in ["bullpup", "p90"] else 0.0
			var body = length * (0.55 if shape == "p90" else 0.42)
			var front = back - body
			_box(root, Vector3(0, 0.03, back - body * 0.5), Vector3(0.055, 0.085, body), main)
			var barrel = maxf(0.08, length * (0.5 if shape == "sniper" else 0.36))
			_tube(root, Vector3(0, 0.045, front - barrel * 0.5), 0.018 if shape == "shotgun" else 0.012, barrel, steel)
			_box(root, Vector3(0, -0.05, 0.0), Vector3(0.035, 0.1, 0.045), grip)
			if shape in ["rifle", "sniper", "shotgun", "mg"] and length > 0.6:
				_box(root, Vector3(0, 0.0, 0.15), Vector3(0.045, 0.09, 0.2), grip)
			if shape in ["rifle", "smg", "mg", "shotgun"]:
				_box(root, Vector3(0, 0.02, front - barrel * 0.2), Vector3(0.048, 0.05, barrel * 0.5), grip)
			var mag_z = 0.09 if shape == "bullpup" else -0.15
			match w["mag_shape"]:
				"box":
					_box(root, Vector3(0, -0.075, mag_z), Vector3(0.035, 0.13, 0.06), steel)
				"curved":
					_box(root, Vector3(0, -0.05, mag_z), Vector3(0.034, 0.09, 0.06), steel)
					_box(root, Vector3(0, -0.12, mag_z - 0.025), Vector3(0.033, 0.08, 0.058), steel, 0.4)
				"drum":
					_box(root, Vector3(0, -0.07, mag_z), Vector3(0.1, 0.11, 0.11), steel)
				"tube":
					_tube(root, Vector3(0, 0.005, front - barrel * 0.4), 0.017, barrel * 0.8, steel)
				"top":
					_box(root, Vector3(0, 0.087, -0.1), Vector3(0.04, 0.025, 0.26), grip)
			if w["silencer"]:
				_tube(root, Vector3(0, 0.045, front - barrel - 0.08), 0.027, 0.18, steel)
			if w["scope"] or w["optic"]:
				_tube(root, Vector3(0, 0.115, -0.08), 0.028, 0.24 if w["scope"] else 0.12, steel)
			else:
				_box(root, Vector3(0, 0.095, back - 0.03), Vector3(0.012, 0.035, 0.02), steel)
				_box(root, Vector3(0, 0.095, front + 0.02), Vector3(0.008, 0.035, 0.015), steel)
			if shape == "mg":
				for x in [-0.05, 0.05]:
					_box(root, Vector3(x, -0.03, front - barrel * 0.7), Vector3(0.012, 0.13, 0.012), steel)

static func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, tilt: float = 0.0) -> void:
	var bm = BoxMesh.new()
	bm.size = size
	_add(parent, bm, pos, color, tilt)

static func _tube(parent: Node3D, pos: Vector3, radius: float, length: float, color: Color) -> void:
	var cm = CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 10
	cm.rings = 0
	_add(parent, cm, pos, color, PI * 0.5)

static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, tilt: float) -> void:
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.45
	m.metallic = 0.4
	mi.material_override = m
	mi.position = pos
	mi.rotation.x = tilt
	parent.add_child(mi)
