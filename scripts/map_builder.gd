extends Node3D
## Обе карты строятся из кода. Возвращают точки появления и укрытия.

const Prop := preload("res://scripts/prop.gd")
const MAPS := {"training": "Тренировочный полигон", "warehouse": "Складской квартал"}

var player_spawn = Vector3.ZERO
var bot_spawns: Array = []
var cover_points: Array = []
var _mats: Dictionary = {}
var _noise: ImageTexture
var geometry: NavigationRegion3D

func build(id: String) -> void:
	geometry = NavigationRegion3D.new()
	add_child(geometry)
	_noise = _noise_texture()
	_environment()
	if id == "warehouse":
		_warehouse()
	else:
		_training()
	_bake()

func _bake() -> void:
	var nm = NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	geometry.navigation_mesh = nm
	geometry.bake_navigation_mesh(false)

func _noise_texture() -> ImageTexture:
	var img = Image.create(128, 128, true, Image.FORMAT_RGB8)
	var rng = RandomNumberGenerator.new()
	rng.seed = 3
	for y in 128:
		for x in 128:
			var v = rng.randf_range(0.82, 1.0)
			if x % 64 == 0 or y % 64 == 0:
				v = 0.65
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func mat(color: Color) -> StandardMaterial3D:
	if not _mats.has(color):
		var m = StandardMaterial3D.new()
		m.albedo_color = color
		m.albedo_texture = _noise
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.5
		m.roughness = 0.9
		_mats[color] = m
	return _mats[color]

func _environment() -> void:
	var env = Environment.new()
	var sky = Sky.new()
	var sm = ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.48, 0.75)
	sm.sky_horizon_color = Color(0.72, 0.74, 0.76)
	sm.ground_horizon_color = Color(0.5, 0.48, 0.45)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = Settings.get_value("shadows")
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)

func box(pos: Vector3, size: Vector3, color: Color, surface: String = "concrete", rot: Vector3 = Vector3.ZERO) -> void:
	var body = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	body.rotation_degrees = rot
	body.set_meta("surface", surface)
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat(color)
	if maxf(size.x, size.z) < 3.0:
		mi.visibility_range_end = Settings.get_value("view_distance") * 0.6
	body.add_child(mi)
	var cs = CollisionShape3D.new()
	var bs = BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	geometry.add_child(body)

func prop(kind: String, pos: Vector3) -> void:
	var p = Prop.new()
	p.kind = kind
	p.position = pos
	add_child(p)

func _ramp(from: Vector3, to: Vector3, width: float, color: Color, surface: String) -> void:
	var d = to - from
	var body_basis = Basis.looking_at(d.normalized(), Vector3.UP)
	var e = body_basis.get_euler()
	var up = body_basis.y
	box(from + d * 0.5 - up * 0.1, Vector3(width, 0.2, d.length()), color, surface,
		Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z)))

func _borders(half_x: float, half_z: float, color: Color) -> void:
	box(Vector3(0, 2.5, -half_z), Vector3(half_x * 2, 5, 0.6), color)
	box(Vector3(0, 2.5, half_z), Vector3(half_x * 2, 5, 0.6), color)
	box(Vector3(-half_x, 2.5, 0), Vector3(0.6, 5, half_z * 2), color)
	box(Vector3(half_x, 2.5, 0), Vector3(0.6, 5, half_z * 2), color)

func _training() -> void:
	var concrete = Color(0.55, 0.55, 0.53)
	var wall = Color(0.62, 0.56, 0.45)
	var wood = Color(0.55, 0.38, 0.2)
	var metal = Color(0.3, 0.36, 0.42)
	box(Vector3(0, -0.5, 0), Vector3(50, 1, 70), concrete)
	_borders(25, 35, wall)
	player_spawn = Vector3(0, 0.1, 25)
	# Стрелковая галерея
	for x in [-9.0, -3.0, 3.0, 9.0]:
		box(Vector3(x, 0.5, 17), Vector3(1.8, 1.0, 0.5), wood, "wood")
	for i in 5:
		bot_spawns.append(Vector3(-10.0 + i * 5.0, 0.1, 6.0 - (i % 3) * 8.0))
	# Площадка на высоте с пандусом
	box(Vector3(17, 2.0, -12), Vector3(10, 0.4, 12), metal, "metal")
	_ramp(Vector3(17, 0, 5), Vector3(17, 2.2, -6), 3.0, metal, "metal")
	bot_spawns.append(Vector3(17, 2.3, -13))
	# Комната
	box(Vector3(-16, 1.5, -10), Vector3(10, 3, 0.4), wall)
	box(Vector3(-21, 1.5, -5), Vector3(0.4, 3, 10), wall)
	box(Vector3(-11, 1.5, -7), Vector3(0.4, 3, 6), wall)
	box(Vector3(-16, 3.1, -5), Vector3(10.4, 0.2, 10.4), metal, "metal")
	# Участки земли и дерева для проверки шагов
	box(Vector3(-14, 0.01, 18), Vector3(8, 0.04, 8), Color(0.36, 0.27, 0.17), "dirt")
	box(Vector3(14, 0.01, 18), Vector3(8, 0.04, 8), wood, "wood")
	for p in [Vector3(-4, 0.5, -2), Vector3(5, 0.5, -10), Vector3(-7, 0.5, -16), Vector3(8, 0.5, 2)]:
		box(p, Vector3(1.6, 1.0, 1.6), wood, "wood")
		cover_points.append(p + Vector3(0, -0.4, -1.6))
	for i in 6:
		prop("crate", Vector3(-3.0 + (i % 3) * 0.85, 0.42 + (i / 3) * 0.85, 12.0))
	for i in 4:
		prop("barrel", Vector3(5.0 + i * 0.9, 0.6, 12.0))

func _warehouse() -> void:
	var ground = Color(0.42, 0.42, 0.41)
	var brick = Color(0.55, 0.3, 0.22)
	var plaster = Color(0.66, 0.6, 0.48)
	var wood = Color(0.55, 0.38, 0.2)
	var metal = Color(0.25, 0.38, 0.36)
	box(Vector3(0, -0.5, 0), Vector3(64, 1, 64), ground)
	_borders(32, 32, brick)
	player_spawn = Vector3(0, 0.1, 28)
	# Два здания с дверными проёмами и комнатами
	for side in [-1.0, 1.0]:
		var cx: float = 18.0 * side
		for z in [-10.0, 10.0]:
			box(Vector3(cx - 5.0, 1.6, z), Vector3(4, 3.2, 0.4), plaster)
			box(Vector3(cx + 5.0, 1.6, z), Vector3(4, 3.2, 0.4), plaster)
		for x in [cx - 7.0, cx + 7.0]:
			box(Vector3(x, 1.6, -6), Vector3(0.4, 3.2, 8), plaster)
			box(Vector3(x, 1.6, 6), Vector3(0.4, 3.2, 8), plaster)
		box(Vector3(cx - 3.0, 1.6, 0), Vector3(8, 3.2, 0.4), plaster)
		box(Vector3(cx, 3.3, -5), Vector3(14.4, 0.2, 10.4), metal, "metal")
		cover_points.append(Vector3(cx - 4.0, 0.1, -3.0))
		cover_points.append(Vector3(cx + 4.0, 0.1, 4.0))
	# Центральная эстакада
	box(Vector3(0, 2.4, -6), Vector3(10, 0.3, 4), metal, "metal")
	_ramp(Vector3(0, 0, 8), Vector3(0, 2.55, -4), 2.6, metal, "metal")
	for x in [-4.8, 4.8]:
		box(Vector3(x, 1.2, -7.8), Vector3(0.3, 2.4, 0.3), metal, "metal")
	# Контейнеры и ящики
	for d in [[-6.0, 14.0, 0.0], [7.0, 16.0, 90.0], [-8.0, -20.0, 90.0], [9.0, -18.0, 0.0], [0.0, -24.0, 0.0]]:
		box(Vector3(d[0], 1.3, d[1]), Vector3(5.0, 2.6, 2.4), metal if d[2] == 0.0 else brick, "metal", Vector3(0, d[2], 0))
	for p in [Vector3(-4, 0.55, 3), Vector3(5, 0.55, 0), Vector3(-3, 0.55, -14), Vector3(4, 0.55, -13),
			Vector3(-12, 0.55, 20), Vector3(13, 0.55, 22), Vector3(-10, 0.55, -2), Vector3(10, 0.55, -4)]:
		box(p, Vector3(1.4, 1.1, 1.4), wood, "wood")
		cover_points.append(Vector3(p.x, 0.1, p.z - 1.5))
	for i in 8:
		prop("crate" if i % 2 == 0 else "barrel", Vector3(-9.0 + i * 2.6, 0.6, 23.0))
	for x in [-20.0, -6.0, 6.0, 20.0]:
		for z in [-26.0, -15.0, -2.0]:
			bot_spawns.append(Vector3(x, 0.1, z))
