extends Node3D
## Руки и оружие от первого лица. Анимации: отдача, перезарядка, смена, осмотр, перевязка.

const DB := preload("res://scripts/weapon_db.gd")
const WeaponModels := preload("res://scripts/weapon_models.gd")

const HIP := {"rifle": Vector3(0.16, -0.17, -0.36), "pistol": Vector3(0.13, -0.15, -0.38), "knife": Vector3(0.2, -0.17, -0.34)}
const ADS := {"rifle": Vector3(0.0, -0.112, -0.3), "pistol": Vector3(0.0, -0.066, -0.34), "knife": Vector3(0.2, -0.17, -0.34)}

var id = "ak47"
var _pivot: Node3D
var _gun: Node3D
var _right: Node3D
var _left: Node3D
var _mag: MeshInstance3D
var _wrap: MeshInstance3D
var _flash: MeshInstance3D
var _kick = 0.0
var _slash = 0.0
var _aim = 0.0
var _bob = 0.0
var _time = 0.0

func _ready() -> void:
	_pivot = Node3D.new()
	add_child(_pivot)
	_right = _arm()
	_left = _arm()
	_mag = _mesh(Vector3(0.032, 0.13, 0.055), Color(0.1, 0.1, 0.1))
	_pivot.add_child(_mag)
	_wrap = _mesh(Vector3(0.085, 0.085, 0.1), Color(0.93, 0.91, 0.85))
	_left.add_child(_wrap)
	_wrap.position = Vector3(0, 0, 0.11)
	_flash = _mesh(Vector3(0.07, 0.07, 0.1), Color(1.0, 0.75, 0.25))
	(_flash.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pivot.add_child(_flash)
	_flash.visible = false
	set_weapon(id)

func _mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _capsule(parent: Node3D, pos: Vector3, radius: float, length: float, color: Color) -> void:
	var mi = MeshInstance3D.new()
	var c = CapsuleMesh.new()
	c.radius = radius
	c.height = length
	c.radial_segments = 8
	c.rings = 2
	mi.mesh = c
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	mi.material_override = m
	mi.rotation_degrees.x = 90
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

## Рука: начало у кисти, предплечье уходит назад по +Z.
func _arm() -> Node3D:
	var n = Node3D.new()
	_pivot.add_child(n)
	_capsule(n, Vector3(0, 0, 0), 0.03, 0.1, Color(0.07, 0.07, 0.08))
	_capsule(n, Vector3(0, 0, 0.19), 0.036, 0.34, Color(0.2, 0.25, 0.17))
	for i in 4:
		_capsule(n, Vector3(-0.026 + i * 0.017, -0.012, -0.05), 0.0085, 0.06, Color(0.07, 0.07, 0.08))
	return n

func set_weapon(new_id: String) -> void:
	id = new_id
	if _pivot == null:
		return
	if _gun != null:
		_gun.queue_free()
	_gun = WeaponModels.build(id)
	_pivot.add_child(_gun)

func kick(melee: bool) -> void:
	if melee:
		_slash = 1.0
	else:
		_kick = 1.0

func muzzle_position() -> Vector3:
	var length: float = DB.WEAPONS[id]["length"]
	return _pivot.global_transform * Vector3(0, 0.04, -length * 0.75)

func _bump(t: float, a: float, b: float) -> float:
	if t <= a or t >= b:
		return 0.0
	return sin(PI * (t - a) / (b - a))

func animate(delta: float, s: Dictionary) -> void:
	_time += delta
	_kick = move_toward(_kick, 0.0, delta * 9.0)
	_slash = move_toward(_slash, 0.0, delta * 2.8)
	_aim = move_toward(_aim, 1.0 if s["aim"] else 0.0, delta * 7.0)
	var speed: float = s["speed"]
	_bob += delta * speed * 2.0
	var w: Dictionary = DB.WEAPONS[id]
	var hold: String = "knife" if w["melee"] else ("rifle" if w["two_handed"] else "pistol")
	var pos: Vector3 = (HIP[hold] as Vector3).lerp(ADS[hold], _aim)
	var rot = Vector3.ZERO
	var bob_k = minf(speed / 4.0, 1.4) * (1.0 - _aim * 0.85)
	pos += Vector3(sin(_bob) * 0.008, -absf(cos(_bob)) * 0.008, 0) * bob_k
	var tremor: float = s["tremor"]
	pos += Vector3(sin(_time * 23.0), sin(_time * 31.0), 0) * tremor * 0.006
	if s["sprint"]:
		rot += Vector3(-0.35, 0.7, 0)
		pos += Vector3(-0.05, -0.04, 0.04)
	pos.z += _kick * 0.045
	rot.x += _kick * 0.09
	rot += Vector3(-_bump(1.0 - _slash, 0.0, 1.0) * 0.5, _bump(1.0 - _slash, 0.1, 0.9) * 1.1, 0)
	pos.z -= _bump(1.0 - _slash, 0.1, 0.8) * 0.18
	var sw: float = s["switch"]
	pos.y -= sw * 0.3
	rot.x -= sw * 0.8
	var r: float = s["reload"]
	var down = _bump(r, 0.0, 1.0)
	rot += Vector3(down * 0.25, 0, down * 0.55)
	pos.y -= down * 0.04
	var ins: float = s["inspect"]
	if ins > 0.0:
		rot += Vector3(_bump(ins, 0.45, 0.95) * 0.5, _bump(ins, 0.05, 0.6) * 1.2,
			_bump(ins, 0.1, 0.55) * 0.7 - _bump(ins, 0.55, 0.95) * 0.9)
		pos += Vector3(-0.09, 0.03, 0.02) * _bump(ins, 0.0, 1.0)

	_right.position = Vector3(0.012, -0.055, 0.02)
	_right.rotation = Vector3(-0.3, 0.3, 0)
	var two: bool = DB.WEAPONS[id]["two_handed"]
	_left.position = Vector3(-0.025, -0.025, -0.27) if two else Vector3(-0.025, -0.07, 0.0)
	_left.rotation = Vector3(-0.3, -0.65, 0)
	_left.visible = id != "knife"
	if w["dual"]:
		_left.position = Vector3(-0.268, -0.055, 0.02)
		_left.rotation = Vector3(-0.3, -0.3, 0)
		pos.x = 0.14
	_gun.visible = true
	_mag.visible = false
	_wrap.visible = false
	if r > 0.0:
		# Левая рука вынимает магазин, приносит новый и досылает.
		var away = _bump(r, 0.1, 0.75)
		_left.position += Vector3(-0.05, -0.25, 0.08) * away
		_mag.visible = r > 0.12 and r < 0.72
		_mag.position = _left.position + Vector3(0.015, 0.06, -0.02)
		_left.position.z += _bump(r, 0.78, 0.96) * 0.1
	if s["healing"]:
		var h: float = s["heal"]
		pos = Vector3(0.05, -0.2, -0.36)
		rot = Vector3(0.1, 0, 0)
		_gun.visible = false
		_left.visible = true
		_left.position = Vector3(-0.06, 0.03, -0.04)
		_left.rotation = Vector3(0.1, -1.0, 0)
		var a = h * TAU * 6.0
		_right.position = _left.position + Vector3(0.09 + cos(a) * 0.05, sin(a) * 0.07, 0.02)
		_right.rotation = Vector3(0, 0.5, 0)
		_wrap.visible = true
		_wrap.scale = Vector3(1.0, 1.0, 0.3 + h)

	_pivot.position = pos
	_pivot.rotation = rot
	var length: float = DB.WEAPONS[id]["length"]
	_flash.position = Vector3(0, 0.04, -length * 0.8)
	_flash.visible = _kick > 0.7
	_flash.scale = Vector3.ONE * float(DB.WEAPONS[id]["flash"]) * 9.0 * randf_range(0.7, 1.2)
	_flash.rotation.z = randf() * TAU
