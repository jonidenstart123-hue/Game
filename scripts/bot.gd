extends CharacterBody3D
## Бот. Режимы: static (мишень), patrol, react, shooter, cover.

signal died(bot)

const Humanoid := preload("res://scripts/humanoid.gd")
const BodyState := preload("res://scripts/body_state.gd")
const WeaponModels := preload("res://scripts/weapon_models.gd")
const Shooting := preload("res://scripts/shooting.gd")

# разброс (град), время реакции (с), пауза между выстрелами (с), урон
const DIFFICULTY := [
	{"title": "Лёгкий", "spread": 7.0, "reaction": 1.3, "interval": 0.7, "damage": 6.0},
	{"title": "Средний", "spread": 4.0, "reaction": 0.7, "interval": 0.4, "damage": 9.0},
	{"title": "Сложный", "spread": 2.0, "reaction": 0.35, "interval": 0.22, "damage": 12.0},
]

var mode = "static"
var game: Node
var body = BodyState.new()
var humanoid: Node3D
var home = Vector3.ZERO
var dead = false

var _path = PackedVector3Array()
var _path_i = 0
var _seen = 0.0
var _fire_wait = 0.0
var _repath = 0.0
var _step = 0.0
var _pool_timer = 0.0
var _shots = 0

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 2 | 16
	var cs = CollisionShape3D.new()
	var cap = CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	humanoid = Humanoid.new()
	humanoid.enemy = true
	add_child(humanoid)
	humanoid.setup(Color(0.42, 0.34, 0.24), self)
	humanoid.armed = mode != "static"
	if humanoid.armed:
		humanoid.set_weapon(WeaponModels.build("ak47", true))
	home = global_position
	rotation.y = PI

func take_hit(part: String, damage: float, dir: Vector3, _shooter: Node) -> bool:
	if dead:
		humanoid.ragdoll.push(dir * damage * 0.2)
		return false
	body.damage(part, damage)
	humanoid.hit_react(dir)
	Sfx.play_at("hurt", global_position + Vector3.UP * 1.5, randf_range(0.9, 1.1))
	_seen = maxf(_seen, 10.0 if mode != "static" else 0.0)
	if mode == "cover":
		_go_to_cover()
	if not body.alive():
		die(dir, part, damage)
		return true
	return false

func die(dir: Vector3, part: String, damage: float) -> void:
	dead = true
	body.health = 0.0
	collision_layer = 0
	collision_mask = 0
	humanoid.die(dir * (15.0 + damage * 0.8), part, velocity)
	velocity = Vector3.ZERO
	Sfx.play_at("fall", global_position)
	game.fx.blood_pool(Vector3(global_position.x, global_position.y + 0.01, global_position.z))
	died.emit(self)

func _physics_process(delta: float) -> void:
	if dead:
		return
	body.tick(delta)
	if not body.alive():
		die(Vector3(0, -0.2, 0.3), "torso", 5.0)
		return
	if body.bleeding > 0.2:
		_pool_timer -= delta
		if _pool_timer <= 0.0:
			_pool_timer = 1.6 / body.bleeding
			game.fx.blood_pool(global_position + Vector3(randf() * 0.2, 0.01, randf() * 0.2))
	var wish = Vector3.ZERO
	var speed = 0.0
	var player: Node3D = game.player
	var sees = mode != "static" and mode != "patrol" and player != null and not player.dead and _can_see(player)
	if sees:
		_seen += delta
		var d = player.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1.0, delta * 8.0))
		humanoid.aim_pitch = atan2(d.y - 0.2, Vector2(d.x, d.z).length())
		if mode == "shooter" or mode == "cover":
			_try_shoot(delta, player)
	else:
		_seen = maxf(0.0, _seen - delta * 0.5)
		humanoid.aim_pitch = 0.0
	if mode == "patrol" or (mode == "shooter" and not sees) or mode == "cover":
		_repath -= delta
		if _path_i >= _path.size() and _repath <= 0.0:
			_repath = randf_range(1.5, 3.5)
			if mode == "patrol":
				_go_to(home + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7)))
			elif mode == "shooter" and player != null:
				_go_to(player.global_position if _seen > 1.0 else home + Vector3(randf_range(-9, 9), 0, randf_range(-9, 9)))
		if _path_i < _path.size():
			var to = _path[_path_i] - global_position
			to.y = 0.0
			if to.length() < 0.35:
				_path_i += 1
			else:
				wish = to.normalized()
				speed = (3.4 if mode == "cover" else 1.6) * body.speed_factor()
				if not sees:
					rotation.y = lerp_angle(rotation.y, atan2(-wish.x, -wish.z), minf(1.0, delta * 6.0))
	velocity.x = wish.x * speed
	velocity.z = wish.z * speed
	velocity.y -= 12.0 * delta
	move_and_slide()
	humanoid.move_speed = Vector2(velocity.x, velocity.z).length()
	humanoid.limp = 1.0 - body.worst_leg() / 100.0
	humanoid.crouching = mode == "cover" and _path_i >= _path.size() and body.health < 100.0 and fmod(_seen, 3.0) < 1.5
	_step += humanoid.move_speed * delta
	if _step > 1.6:
		_step = 0.0
		Sfx.play_at("step_concrete", global_position)

func _can_see(player: Node3D) -> bool:
	var from = global_position + Vector3.UP * 1.6
	var to: Vector3 = player.global_position + Vector3.UP * player.eye_height()
	var d = to - from
	if d.length() > 45.0:
		return false
	# Без урона бот замечает только то, что перед ним.
	if _seen <= 0.0 and (-global_transform.basis.z).dot(d.normalized()) < 0.2 and d.length() > 6.0:
		return false
	var q = PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _try_shoot(delta: float, player: Node3D) -> void:
	var d: Dictionary = DIFFICULTY[int(Settings.get_value("difficulty"))]
	if _seen < float(d["reaction"]) or not body.can_use_two_handed():
		return
	_fire_wait -= delta
	if _fire_wait > 0.0:
		return
	_shots += 1
	_fire_wait = float(d["interval"]) * (4.0 if _shots % 5 == 0 else 1.0)
	var from = global_position + Vector3.UP * (1.1 if humanoid.crouching else 1.5)
	var target: Vector3 = player.global_position + Vector3.UP * randf_range(0.5, player.eye_height())
	var spread: float = deg_to_rad(float(d["spread"]) * body.spread_factor())
	var dir = (target - from).normalized()
	dir = (dir + Vector3(randfn(0, spread * 0.5), randfn(0, spread * 0.5), randfn(0, spread * 0.5))).normalized()
	var own: Array = [get_rid()]
	for h in humanoid.hitboxes:
		own.append((h["area"] as Area3D).get_rid())
	var r = Shooting.fire(game, from, dir, 60.0, float(d["damage"]), self, own)
	game.fx.tracer(from + dir * 0.7, r["point"])
	Sfx.play_at("shot_rifle", from, randf_range(0.9, 1.0))

func _go_to(target: Vector3) -> void:
	var map = get_world_3d().navigation_map
	_path = NavigationServer3D.map_get_path(map, global_position, target, true)
	_path_i = 0

func _go_to_cover() -> void:
	if game.map.cover_points.is_empty() or game.player == null:
		return
	var best = global_position
	var best_score = INF
	for p in game.map.cover_points:
		var point: Vector3 = p
		var q = PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.6,
			game.player.global_position + Vector3.UP * 1.5, 1)
		var hidden = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		var score = global_position.distance_to(point) + (0.0 if hidden else 100.0)
		if score < best_score:
			best_score = score
			best = point
	_go_to(best)
