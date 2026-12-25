extends Node3D
## Пулы трассеров, искр, брызг крови и пятен.

var _pools: Dictionary = {}
var _index: Dictionary = {}

func _ready() -> void:
	_make_pool("tracer", 16, _box(Vector3(0.012, 0.012, 1.0), Color(1.0, 0.85, 0.4), true))
	_make_pool("spark", 30, _box(Vector3(0.05, 0.05, 0.05), Color(1.0, 0.7, 0.3), true))
	_make_pool("blood", 40, _box(Vector3(0.04, 0.04, 0.04), Color(0.45, 0.0, 0.0), false))
	_make_pool("hole", 40, _box(Vector3(0.07, 0.07, 0.008), Color(0.05, 0.05, 0.05), true))
	_make_pool("pool", 30, _disc(Color(0.3, 0.0, 0.0)))

func _mat(color: Color, unshaded: bool) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _box(size: Vector3, color: Color, unshaded: bool) -> Mesh:
	var b = BoxMesh.new()
	b.size = size
	b.material = _mat(color, unshaded)
	return b

func _disc(color: Color) -> Mesh:
	var c = CylinderMesh.new()
	c.top_radius = 0.12
	c.bottom_radius = 0.12
	c.height = 0.004
	c.radial_segments = 10
	c.material = _mat(color, false)
	return c

func _make_pool(id: String, count: int, mesh: Mesh) -> void:
	var list: Array = []
	for i in count:
		var mi = MeshInstance3D.new()
		mi.mesh = mesh
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("life", 0.0)
		mi.set_meta("vel", Vector3.ZERO)
		add_child(mi)
		list.append(mi)
	_pools[id] = list
	_index[id] = 0

func _take(id: String) -> MeshInstance3D:
	var list: Array = _pools[id]
	var i: int = _index[id]
	_index[id] = (i + 1) % list.size()
	var mi: MeshInstance3D = list[i]
	mi.visible = true
	mi.scale = Vector3.ONE
	mi.set_meta("vel", Vector3.ZERO)
	return mi

func tracer(from: Vector3, to: Vector3) -> void:
	var d = to - from
	if d.length() < 1.0:
		return
	var mi = _take("tracer")
	mi.global_transform = Transform3D(Basis(Quaternion(Vector3.BACK, d.normalized())), from + d * 0.5)
	mi.scale = Vector3(1, 1, d.length())
	mi.set_meta("life", 0.05)

func impact(pos: Vector3, normal: Vector3) -> void:
	var hole = _take("hole")
	hole.global_transform = Transform3D(Basis(Quaternion(Vector3.BACK, normal)), pos + normal * 0.006)
	hole.set_meta("life", 12.0)
	_burst("spark", pos, normal, 4, 0.15)

func blood(pos: Vector3, dir: Vector3) -> void:
	if Settings.get_value("effects"):
		_burst("blood", pos, dir, 8, 0.45)

func blood_pool(pos: Vector3) -> void:
	var mi = _take("pool")
	mi.global_position = pos
	mi.scale = Vector3.ONE * randf_range(0.4, 1.3)
	mi.set_meta("life", 25.0)

func _burst(id: String, pos: Vector3, dir: Vector3, count: int, life: float) -> void:
	for i in count:
		var mi = _take(id)
		mi.global_position = pos
		mi.set_meta("life", life)
		mi.set_meta("vel", dir * randf_range(1.0, 2.5) + Vector3(randf() - 0.5, randf() - 0.3, randf() - 0.5) * 2.0)

func _process(delta: float) -> void:
	for id in _pools:
		for mi in _pools[id]:
			if not mi.visible:
				continue
			var life: float = mi.get_meta("life") - delta
			mi.set_meta("life", life)
			if life <= 0.0:
				mi.visible = false
				continue
			var v: Vector3 = mi.get_meta("vel")
			if v != Vector3.ZERO:
				v.y -= 9.8 * delta
				mi.set_meta("vel", v)
				mi.global_position += v * delta
