extends Node3D
## Скелетный персонаж: модель assets/models/operator.glb или встроенный запасной манекен.
## Корень смотрит в -Z, начало координат на уровне стоп.

const Ragdoll := preload("res://scripts/ragdoll.gd")
const MODEL := "res://assets/models/operator.glb"
# Если положить сюда свою модель противника, боты возьмут её. Иначе перекрашивается боец.
const ENEMY_MODEL := "res://assets/models/terrorist.glb"
const ENEMY_TINT := Color(1.0, 0.78, 0.52)

# ключ: [варианты имён кости]
const BONE_NAMES := {
	"hips": ["hips", "pelvis"], "spine": ["spine"], "chest": ["spine2", "spine02", "chest", "spine1", "spine01"],
	"neck": ["neck"], "head": ["head"], "head_end": ["headtopend", "headend", "headfront"],
	"l_upperarm": ["leftarm", "leftupperarm"], "l_forearm": ["leftforearm", "leftlowerarm"], "l_hand": ["lefthand"],
	"r_upperarm": ["rightarm", "rightupperarm"], "r_forearm": ["rightforearm", "rightlowerarm"], "r_hand": ["righthand"],
	"l_thigh": ["leftupleg", "leftupperleg"], "l_shin": ["leftleg", "leftlowerleg"], "l_foot": ["leftfoot"],
	"r_thigh": ["rightupleg", "rightupperleg"], "r_shin": ["rightleg", "rightlowerleg"], "r_foot": ["rightfoot"],
}
# часть тела: [кость, кость-конец, радиус]
const HITBOXES := [
	["head", "head", "head_end", 0.13], ["torso", "hips", "chest", 0.19], ["torso", "chest", "neck", 0.2],
	["l_arm", "l_upperarm", "l_forearm", 0.07], ["l_arm", "l_forearm", "l_hand", 0.06],
	["r_arm", "r_upperarm", "r_forearm", 0.07], ["r_arm", "r_forearm", "r_hand", 0.06],
	["l_leg", "l_thigh", "l_shin", 0.1], ["l_leg", "l_shin", "l_foot", 0.08],
	["r_leg", "r_thigh", "r_shin", 0.1], ["r_leg", "r_shin", "r_foot", 0.08],
]

var enemy := false
var skeleton: Skeleton3D
var bones: Dictionary = {}
var hitboxes: Array = []
var ragdoll: Node3D
var weapon_holder: Node3D

# Состояние, которое задаёт владелец
var move_speed = 0.0
var crouching = false
var airborne = false
var armed = true
var aim_pitch = 0.0
var limp = 0.0

var _phase = 0.0
var _crouch = 0.0
var _air = 0.0
var _land = 0.0
var _hit = Vector3.ZERO
var _rel = Transform3D.IDENTITY
var _scale = 1.0

func setup(tint: Color = Color(0.25, 0.3, 0.2), owner_node: Node = null) -> void:
	process_priority = 10
	if ResourceLoader.exists(MODEL):
		_load_model()
	if skeleton == null:
		_build_mannequin(tint)
	_rel = _relative_transform(skeleton)
	_make_hitboxes(owner_node)
	_make_weapon()

func _norm(n: String) -> String:
	return n.to_lower().replace("mixamorig", "").replace(":", "").replace("_", "").replace(" ", "").replace(".", "")

func _map_bones() -> bool:
	var names: Array = []
	for i in skeleton.get_bone_count():
		names.append(_norm(skeleton.get_bone_name(i)))
	for key in BONE_NAMES:
		for candidate in BONE_NAMES[key]:
			var idx = names.find(candidate)
			if idx != -1:
				bones[key] = idx
				break
	for key in BONE_NAMES:
		if not bones.has(key):
			if key == "head_end":
				continue
			if key == "chest" and bones.has("spine"):
				bones["chest"] = bones["spine"]
				continue
			push_warning("Не найдена кость: " + key)
			return false
	return true

func _relative_transform(node: Node3D) -> Transform3D:
	var t = Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != self:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

func _load_model() -> void:
	var own = enemy and ResourceLoader.exists(ENEMY_MODEL)
	var scene: PackedScene = load(ENEMY_MODEL if own else MODEL)
	var model: Node3D = scene.instantiate()
	add_child(model)
	var found = model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		model.queue_free()
		return
	skeleton = found[0]
	if not _map_bones():
		model.queue_free()
		skeleton = null
		bones.clear()
		return
	if enemy and not own:
		_tint(model)
	model.rotation.y = PI
	var t = _relative_transform(skeleton)
	var head_y: float = (t * skeleton.get_bone_global_rest(bones["head"]).origin).y
	var foot_y: float = (t * skeleton.get_bone_global_rest(bones["l_foot"]).origin).y
	_scale = 1.55 / maxf(0.01, head_y - foot_y)
	model.scale = Vector3.ONE * _scale
	var hips = t * skeleton.get_bone_global_rest(bones["hips"]).origin
	model.position = Vector3(-hips.x * _scale, 0.09 - foot_y * _scale, -hips.z * _scale)

func _tint(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		for i in mi.mesh.get_surface_count():
			var m = mi.get_active_material(i)
			if m is BaseMaterial3D:
				var copy: BaseMaterial3D = m.duplicate()
				copy.albedo_color *= ENEMY_TINT
				mi.set_surface_override_material(i, copy)

func _build_mannequin(tint: Color) -> void:
	skeleton = Skeleton3D.new()
	add_child(skeleton)
	var defs = [
		["Hips", "", Vector3(0, 0.98, 0)], ["Spine", "Hips", Vector3(0, 1.12, 0)],
		["Spine2", "Spine", Vector3(0, 1.3, 0)], ["Neck", "Spine2", Vector3(0, 1.52, 0)],
		["Head", "Neck", Vector3(0, 1.6, 0)], ["HeadTop_End", "Head", Vector3(0, 1.82, 0)],
		["LeftArm", "Spine2", Vector3(-0.21, 1.45, 0)], ["LeftForeArm", "LeftArm", Vector3(-0.49, 1.45, 0)],
		["LeftHand", "LeftForeArm", Vector3(-0.75, 1.45, 0)],
		["RightArm", "Spine2", Vector3(0.21, 1.45, 0)], ["RightForeArm", "RightArm", Vector3(0.49, 1.45, 0)],
		["RightHand", "RightForeArm", Vector3(0.75, 1.45, 0)],
		["LeftUpLeg", "Hips", Vector3(-0.11, 0.95, 0)], ["LeftLeg", "LeftUpLeg", Vector3(-0.11, 0.52, 0)],
		["LeftFoot", "LeftLeg", Vector3(-0.11, 0.09, 0)],
		["RightUpLeg", "Hips", Vector3(0.11, 0.95, 0)], ["RightLeg", "RightUpLeg", Vector3(0.11, 0.52, 0)],
		["RightFoot", "RightLeg", Vector3(0.11, 0.09, 0)],
	]
	var world: Dictionary = {}
	for d in defs:
		var idx = skeleton.add_bone(d[0])
		world[d[0]] = d[2]
		var local: Vector3 = d[2]
		if d[1] != "":
			skeleton.set_bone_parent(idx, skeleton.find_bone(d[1]))
			local = d[2] - world[d[1]]
		skeleton.set_bone_rest(idx, Transform3D(Basis.IDENTITY, local))
	skeleton.reset_bone_poses()
	_map_bones()
	var skin = Color(0.72, 0.52, 0.4)
	var dark = Color(0.08, 0.08, 0.09)
	_part("Hips", Vector3(0, 0.02, 0), Vector3(0.3, 0.2, 0.2), tint.darkened(0.3))
	_part("Spine", Vector3(0, 0.1, 0), Vector3(0.3, 0.24, 0.19), tint)
	_part("Spine2", Vector3(0, 0.09, 0), Vector3(0.4, 0.3, 0.23), dark)
	_part("Head", Vector3(0, 0.1, 0), Vector3(0.19, 0.24, 0.21), skin, true)
	_part("Head", Vector3(0, 0.19, 0.01), Vector3(0.21, 0.11, 0.23), dark, true)
	_part("Head", Vector3(-0.045, 0.11, -0.1), Vector3(0.028, 0.018, 0.015), dark)
	_part("Head", Vector3(0.045, 0.11, -0.1), Vector3(0.028, 0.018, 0.015), dark)
	for s in [["Left", -1.0], ["Right", 1.0]]:
		var side: String = s[0]
		var x: float = s[1]
		_limb(side + "Arm", Vector3(0.28 * x, 0, 0), 0.062, tint)
		_limb(side + "ForeArm", Vector3(0.26 * x, 0, 0), 0.05, tint.lightened(0.05))
		_part(side + "Hand", Vector3(0.05 * x, 0, 0), Vector3(0.12, 0.055, 0.085), dark)
		_limb(side + "UpLeg", Vector3(0, -0.43, 0), 0.09, tint.darkened(0.2))
		_limb(side + "Leg", Vector3(0, -0.43, 0), 0.07, tint.darkened(0.25))
		_part(side + "Foot", Vector3(0, -0.035, -0.055), Vector3(0.12, 0.11, 0.26), Color(0.18, 0.12, 0.08))

func _attach(bone: String) -> BoneAttachment3D:
	var a = BoneAttachment3D.new()
	skeleton.add_child(a)
	a.bone_name = bone
	return a

func _mat(color: Color) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m

func _part(bone: String, offset: Vector3, size: Vector3, color: Color, round_shape: bool = false) -> void:
	var mi = MeshInstance3D.new()
	if round_shape:
		var s = SphereMesh.new()
		s.radius = 0.5
		s.height = 1.0
		s.radial_segments = 14
		s.rings = 7
		mi.mesh = s
		mi.scale = size
	else:
		var b = BoxMesh.new()
		b.size = size
		mi.mesh = b
	mi.material_override = _mat(color)
	mi.position = offset
	_attach(bone).add_child(mi)

func _limb(bone: String, to: Vector3, radius: float, color: Color) -> void:
	var mi = MeshInstance3D.new()
	var c = CapsuleMesh.new()
	c.radius = radius
	c.height = to.length() + radius
	c.radial_segments = 10
	c.rings = 3
	mi.mesh = c
	mi.material_override = _mat(color)
	mi.position = to * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, to.normalized()))
	_attach(bone).add_child(mi)

func bone_world(key: String) -> Vector3:
	if key == "head_end" and not bones.has("head_end"):
		return bone_world("head") + global_transform.basis.y * 0.22
	return skeleton.global_transform * skeleton.get_bone_global_pose(bones[key]).origin

func _make_hitboxes(owner_node: Node) -> void:
	for h in HITBOXES:
		var area = Area3D.new()
		area.collision_layer = 4
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("part", h[0])
		area.set_meta("owner", owner_node)
		var shape = CollisionShape3D.new()
		var cap = CapsuleShape3D.new()
		cap.radius = h[3]
		cap.height = 0.5
		shape.shape = cap
		area.add_child(shape)
		add_child(area)
		area.top_level = true
		hitboxes.append({"area": area, "shape": cap, "a": h[1], "b": h[2], "part": h[0]})

static func segment_transform(a: Vector3, b: Vector3) -> Transform3D:
	var dir = b - a
	if dir.length() < 0.001:
		return Transform3D(Basis.IDENTITY, a)
	return Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())), (a + b) * 0.5)

func _update_hitboxes() -> void:
	for h in hitboxes:
		var a = bone_world(h["a"])
		var b = bone_world(h["b"])
		var cap: CapsuleShape3D = h["shape"]
		cap.height = maxf(cap.radius * 2.0, a.distance_to(b) + cap.radius)
		(h["area"] as Area3D).global_transform = segment_transform(a, b)

func _make_weapon() -> void:
	weapon_holder = Node3D.new()
	add_child(weapon_holder)

func set_weapon(model: Node3D) -> void:
	for c in weapon_holder.get_children():
		c.queue_free()
	if model != null:
		weapon_holder.add_child(model)

func hit_react(dir: Vector3) -> void:
	_hit = global_transform.basis.inverse() * dir.normalized()

func land() -> void:
	_land = 1.0

## Поворачивает кость так, чтобы она смотрела на дочернюю в направлении dir (в осях персонажа).
func _point(key: String, child: String, dir: Vector3) -> void:
	var b: int = bones[key]
	var c: int = bones[child]
	var rest = skeleton.get_bone_global_rest(b)
	var current = (skeleton.get_bone_global_rest(c).origin - rest.origin).normalized()
	var target = (_rel.basis.orthonormalized().inverse() * dir).normalized()
	_set_global_basis(b, Basis(Quaternion(current, target)) * rest.basis.orthonormalized())

func _set_global_basis(b: int, global_basis_target: Basis) -> void:
	var p = skeleton.get_bone_parent(b)
	var parent_basis = Basis.IDENTITY
	if p >= 0:
		parent_basis = skeleton.get_bone_global_pose(p).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(b, (parent_basis.inverse() * global_basis_target).orthonormalized().get_rotation_quaternion())

## Добавочный поворот вокруг оси персонажа поверх позы покоя.
func _turn(key: String, axis: Vector3, angle: float) -> void:
	var b: int = bones[key]
	var skel_axis = (_rel.basis.orthonormalized().inverse() * axis).normalized()
	_set_global_basis(b, Basis(skel_axis, angle) * skeleton.get_bone_global_rest(b).basis.orthonormalized())

func _process(delta: float) -> void:
	if skeleton == null:
		return
	if ragdoll == null:
		_animate(delta)
	_update_hitboxes()
	_place_weapon()

func _animate(delta: float) -> void:
	_crouch = move_toward(_crouch, 1.0 if crouching else 0.0, delta * 5.0)
	_air = move_toward(_air, 1.0 if airborne else 0.0, delta * 6.0)
	_land = move_toward(_land, 0.0, delta * 4.0)
	_hit = _hit.move_toward(Vector3.ZERO, delta * 4.0)
	_phase += delta * (move_speed * 2.3 if move_speed > 0.2 else 0.0)

	_procedural_lower(delta)
	_upper_body()

func _procedural_lower(_delta: float) -> void:
	var moving = clampf(move_speed / 1.5, 0.0, 1.0)
	var amp = clampf(0.25 + move_speed * 0.1, 0.0, 0.85) * moving
	var drop = _crouch * 0.38 + _land * 0.14 + absf(sin(_phase)) * 0.04 * moving
	var hips: int = bones["hips"]
	var parent = skeleton.get_bone_parent(hips)
	var parent_xf = skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var offset = _rel.basis.inverse() * Vector3(0, -drop, 0)
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_rest(hips).origin + parent_xf.basis.inverse() * offset)
	skeleton.set_bone_pose_rotation(hips, skeleton.get_bone_rest(hips).basis.get_rotation_quaternion())
	for s in [["l", 0.0, -1.0], ["r", PI, 1.0]]:
		var side: String = s[0]
		var ph: float = _phase + float(s[1])
		var swing = sin(ph) * amp
		var knee = maxf(0.0, cos(ph)) * amp * 1.4
		if side == "l":
			swing *= 1.0 - limp * 0.6
		var thigh = swing + _crouch * 1.15 + _air * 0.7 + _land * 0.45
		var shin = thigh - knee - _crouch * 2.05 - _air * 1.2 - _land * 0.9
		var x = 0.03 * float(s[2])
		_point(side + "_thigh", side + "_shin", Vector3(x, -cos(thigh), -sin(thigh)))
		_point(side + "_shin", side + "_foot", Vector3(0, -cos(shin), -sin(shin)))

func _upper_body() -> void:
	var lean = _crouch * 0.25 + clampf(move_speed - 3.0, 0.0, 4.0) * 0.05
	var back = _hit.z * 0.5
	var spine_basis_angle = aim_pitch * 0.5 - lean + back
	_turn("spine", Vector3.RIGHT, spine_basis_angle)
	if bones["chest"] != bones["spine"]:
		_turn("chest", Vector3.RIGHT, spine_basis_angle + aim_pitch * 0.3)
	_turn("head", Vector3.RIGHT, aim_pitch * 0.8 + _hit.length() * 0.25)
	var pitch = Basis(Vector3.RIGHT, aim_pitch)
	if armed:
		_point("r_upperarm", "r_forearm", pitch * Vector3(0.25, -0.85, -0.35))
		_point("r_forearm", "r_hand", pitch * Vector3(-0.35, 0.15, -0.92))
		_point("l_upperarm", "l_forearm", pitch * Vector3(0.1, -0.6, -0.8))
		_point("l_forearm", "l_hand", pitch * Vector3(0.7, 0.25, -0.67))
	else:
		var sw = sin(_phase) * clampf(move_speed * 0.12, 0.0, 0.6)
		_point("r_upperarm", "r_forearm", Vector3(0.15, -1.0, sw))
		_point("r_forearm", "r_hand", Vector3(0.05, -1.0, sw - 0.2))
		_point("l_upperarm", "l_forearm", Vector3(-0.15, -1.0, -sw))
		_point("l_forearm", "l_hand", Vector3(-0.05, -1.0, -sw - 0.2))

func _place_weapon() -> void:
	if weapon_holder.get_child_count() == 0 or ragdoll != null:
		return
	var hand = bone_world("r_hand")
	var b = global_transform.basis.orthonormalized() * Basis(Vector3.RIGHT, aim_pitch)
	weapon_holder.global_transform = Transform3D(b, hand + b * Vector3(0, 0.03, -0.1))

func die(impulse: Vector3, part: String, velocity: Vector3) -> void:
	if ragdoll != null:
		return
	for h in hitboxes:
		(h["area"] as Area3D).collision_layer = 0
	ragdoll = Ragdoll.new()
	add_child(ragdoll)
	ragdoll.start(self, impulse, part, velocity)
	set_weapon(null)
