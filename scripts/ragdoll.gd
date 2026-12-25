extends Node3D
## Физический ragdoll: твёрдые тела с суставами, кости скелета следуют за телами.

# имя, кость, конец, радиус, масса, родитель, угол качания (град), угол скручивания
const SEGMENTS := [
	["pelvis", "hips", "spine", 0.14, 14.0, "", 0, 0],
	["chest", "spine", "neck", 0.17, 24.0, "pelvis", 25, 20],
	["head", "head", "head_end", 0.11, 5.0, "chest", 35, 30],
	["l_uarm", "l_upperarm", "l_forearm", 0.06, 2.5, "chest", 75, 30],
	["l_farm", "l_forearm", "l_hand", 0.05, 1.8, "l_uarm", 65, 10],
	["r_uarm", "r_upperarm", "r_forearm", 0.06, 2.5, "chest", 75, 30],
	["r_farm", "r_forearm", "r_hand", 0.05, 1.8, "r_uarm", 65, 10],
	["l_thigh", "l_thigh", "l_shin", 0.09, 9.0, "pelvis", 55, 15],
	["l_shin", "l_shin", "l_foot", 0.07, 5.0, "l_thigh", 60, 5],
	["r_thigh", "r_thigh", "r_shin", 0.09, 9.0, "pelvis", 55, 15],
	["r_shin", "r_shin", "r_foot", 0.07, 5.0, "r_thigh", 60, 5],
]

var bodies: Dictionary = {}
var _links: Array = []  # [индекс кости, тело, смещение]
var _humanoid: Node3D

func start(humanoid: Node3D, impulse: Vector3, part: String, velocity: Vector3) -> void:
	_humanoid = humanoid
	process_priority = 20
	var skel: Skeleton3D = humanoid.skeleton
	var damping: float = Settings.get_value("rag_damping")
	var swing_k: float = Settings.get_value("rag_swing")
	for s in SEGMENTS:
		var a: Vector3 = humanoid.bone_world(s[1])
		var b: Vector3 = humanoid.bone_world(s[2])
		var body = RigidBody3D.new()
		body.top_level = true
		body.mass = s[4]
		body.collision_layer = 8
		body.collision_mask = 1 | 16
		body.linear_damp = damping * 0.4
		body.angular_damp = damping * 4.0
		body.gravity_scale = Settings.get_value("rag_gravity")
		var shape = CollisionShape3D.new()
		var cap = CapsuleShape3D.new()
		cap.radius = s[3]
		cap.height = maxf(float(s[3]) * 2.0, a.distance_to(b))
		shape.shape = cap
		body.add_child(shape)
		add_child(body)
		body.global_transform = humanoid.segment_transform(a, b)
		body.linear_velocity = velocity
		bodies[s[0]] = body
		var bone: int = humanoid.bones[s[1]]
		var bone_xf: Transform3D = skel.global_transform * skel.get_bone_global_pose(bone)
		_links.append([bone, body, body.global_transform.affine_inverse() * bone_xf])
		if s[5] != "":
			var joint = ConeTwistJoint3D.new()
			joint.top_level = true
			add_child(joint)
			var dir = (b - a).normalized()
			joint.global_transform = Transform3D(Basis(Quaternion(Vector3.RIGHT, dir)), a)
			joint.node_a = joint.get_path_to(bodies[s[5]])
			joint.node_b = joint.get_path_to(body)
			joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(float(s[6]) * swing_k))
			joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(float(s[7]) * swing_k))
	_links.sort_custom(func(x, y): return x[0] < y[0])
	var target = "chest"
	match part:
		"head": target = "head"
		"l_arm": target = "l_uarm"
		"r_arm": target = "r_uarm"
		"l_leg": target = "l_thigh"
		"r_leg": target = "r_thigh"
	var k: float = Settings.get_value("rag_impulse")
	(bodies[target] as RigidBody3D).apply_central_impulse(impulse * k)

func push(impulse: Vector3) -> void:
	if bodies.has("chest"):
		(bodies["chest"] as RigidBody3D).apply_central_impulse(impulse)

func _process(_delta: float) -> void:
	if _humanoid == null:
		return
	var skel: Skeleton3D = _humanoid.skeleton
	var to_skel = skel.global_transform.affine_inverse()
	for link in _links:
		var bone: int = link[0]
		var body: RigidBody3D = link[1]
		var offset: Transform3D = link[2]
		var pose: Transform3D = to_skel * body.global_transform * offset
		var parent = skel.get_bone_parent(bone)
		var local = pose
		if parent >= 0:
			local = skel.get_bone_global_pose(parent).affine_inverse() * pose
		skel.set_bone_pose_position(bone, local.origin)
		skel.set_bone_pose_rotation(bone, local.basis.orthonormalized().get_rotation_quaternion())
