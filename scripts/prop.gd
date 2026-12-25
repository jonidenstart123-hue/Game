extends RigidBody3D
## Физический предмет: ящик разрушается, бочка катается и отлетает.

signal broken

var kind = "crate"
var hp = 60.0

func _ready() -> void:
	collision_layer = 16
	collision_mask = 1 | 16
	mass = 12.0 if kind == "crate" else 25.0
	set_meta("surface", "wood" if kind == "crate" else "metal")
	var mi = MeshInstance3D.new()
	var cs = CollisionShape3D.new()
	var m = StandardMaterial3D.new()
	if kind == "crate":
		var bm = BoxMesh.new()
		bm.size = Vector3.ONE * 0.8
		mi.mesh = bm
		var bs = BoxShape3D.new()
		bs.size = Vector3.ONE * 0.8
		cs.shape = bs
		m.albedo_color = Color(0.68, 0.48, 0.24)
	else:
		var cm = CylinderMesh.new()
		cm.top_radius = 0.35
		cm.bottom_radius = 0.35
		cm.height = 1.1
		cm.radial_segments = 14
		mi.mesh = cm
		var cy = CylinderShape3D.new()
		cy.radius = 0.35
		cy.height = 1.1
		cs.shape = cy
		m.albedo_color = Color(0.6, 0.12, 0.1)
		m.metallic = 0.6
		m.roughness = 0.4
		hp = 1.0e9
	mi.material_override = m
	mi.visibility_range_end = Settings.get_value("view_distance") * 0.6
	add_child(mi)
	add_child(cs)

func shot(damage: float, point: Vector3, dir: Vector3) -> void:
	apply_impulse(dir * damage * 0.12, point - global_position)
	hp -= damage
	if hp <= 0.0:
		Sfx.play_at("break", global_position)
		for i in 6:
			var shard = RigidBody3D.new()
			shard.collision_layer = 0
			shard.collision_mask = 1
			var mi = MeshInstance3D.new()
			var bm = BoxMesh.new()
			bm.size = Vector3(0.4, 0.08, 0.2)
			mi.mesh = bm
			var cs = CollisionShape3D.new()
			var bs = BoxShape3D.new()
			bs.size = bm.size
			cs.shape = bs
			shard.add_child(mi)
			shard.add_child(cs)
			get_parent().add_child(shard)
			shard.global_position = global_position + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.6
			shard.linear_velocity = dir * 2.0 + Vector3(randf() - 0.5, randf(), randf() - 0.5) * 4.0
			shard.get_tree().create_timer(5.0).timeout.connect(shard.queue_free)
		broken.emit()
		queue_free()
