extends RefCounted
## Общий луч выстрела для игрока и ботов.

## Возвращает словарь {point, killed, part} и наносит урон.
static func fire(world: Node3D, from: Vector3, dir: Vector3, reach: float, damage: float, shooter: Node, exclude: Array) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var to = from + dir * reach
	var q = PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8 | 16, exclude)
	q.collide_with_areas = true
	var hit = space.intersect_ray(q)
	if hit.is_empty():
		return {"point": to, "killed": false, "part": ""}
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var col: Object = hit["collider"]
	var result = {"point": point, "killed": false, "part": ""}
	if col is Area3D and col.has_meta("part"):
		var victim: Node = col.get_meta("owner")
		var part: String = col.get_meta("part")
		if victim != null and victim != shooter and victim.has_method("take_hit"):
			result["part"] = part
			result["killed"] = victim.take_hit(part, damage, dir, shooter)
			world.fx.blood(point, dir)
			Sfx.play_at("headshot" if part == "head" else "hit", point)
	elif col.has_method("shot"):
		col.shot(damage, point, dir)
		world.fx.impact(point, normal)
	elif col is RigidBody3D:
		(col as RigidBody3D).apply_impulse(dir * damage * 0.12, point - (col as RigidBody3D).global_position)
	else:
		world.fx.impact(point, normal)
		Sfx.play_at("impact", point)
	return result
