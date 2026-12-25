extends CharacterBody3D
## Игрок: движение, стрельба, лечение, вид от первого и третьего лица.

signal died

const Humanoid := preload("res://scripts/humanoid.gd")
const BodyState := preload("res://scripts/body_state.gd")
const DB := preload("res://scripts/weapon_db.gd")
const WeaponModels := preload("res://scripts/weapon_models.gd")
const Viewmodel := preload("res://scripts/viewmodel.gd")
const Shooting := preload("res://scripts/shooting.gd")

var game: Node
var body = BodyState.new()
var humanoid: Node3D
var camera: Camera3D
var viewmodel: Node3D
var dead = false
var third_person = false

# Ввод, заполняется HUD или клавиатурой
var input_move = Vector2.ZERO
var input_fire = false
var input_aim = false
var input_sprint = false
var input_crouch = false

var weapon = "ak47"
var loadout = ["ak47", "pistol", "knife"]
var ammo: Dictionary = {}
var reserve: Dictionary = {}
var reload_left = 0.0
var switch_left = 0.0
var heal_left = 0.0
var heal_item = ""
var inspect_left = 0.0

var yaw = 0.0
var pitch = 0.0
var recoil = 0.0
var shake = 0.0
var _fire_wait = 0.0
var _fired_latch = false
var _crouch_k = 0.0
var _step = 0.0
var _was_on_floor = true
var _fall_speed = 0.0
var _jump = false
var _shape: CapsuleShape3D
var _cs: CollisionShape3D

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 2 | 16
	_shape = CapsuleShape3D.new()
	_shape.radius = 0.32
	_shape.height = 1.8
	_cs = CollisionShape3D.new()
	_cs.shape = _shape
	_cs.position.y = 0.9
	add_child(_cs)
	humanoid = Humanoid.new()
	add_child(humanoid)
	humanoid.setup(Color(0.2, 0.27, 0.2), self)
	camera = Camera3D.new()
	camera.top_level = true
	camera.near = 0.03
	camera.far = Settings.get_value("view_distance")
	add_child(camera)
	camera.current = true
	viewmodel = Viewmodel.new()
	camera.add_child(viewmodel)
	reset_ammo()
	set_weapon(weapon, true)
	set_view(false)

func reset_ammo() -> void:
	for id in DB.ORDER:
		ammo[id] = int(DB.WEAPONS[id]["mag"])
		reserve[id] = int(DB.WEAPONS[id]["reserve"])

func eye_height() -> float:
	return lerpf(1.62, 1.12, _crouch_k)

func set_view(tps: bool) -> void:
	third_person = tps
	humanoid.visible = tps
	viewmodel.visible = not tps

func set_weapon(id: String, instant: bool = false) -> void:
	if heal_left > 0.0 or dead:
		return
	if DB.WEAPONS[id]["two_handed"] and not body.can_use_two_handed():
		game.message("Рука слишком повреждена для этого оружия")
		return
	loadout[_slot(id)] = id
	weapon = id
	reload_left = 0.0
	inspect_left = 0.0
	switch_left = 0.0 if instant else 0.45
	viewmodel.set_weapon(id)
	humanoid.set_weapon(WeaponModels.build(id, true))
	if not instant:
		Sfx.play("switch")

func next_weapon() -> void:
	set_weapon(loadout[(_slot(weapon) + 1) % 3])

## 0 — основное оружие, 1 — пистолет, 2 — нож.
func _slot(id: String) -> int:
	if DB.WEAPONS[id]["melee"]:
		return 2
	return 0 if DB.WEAPONS[id]["two_handed"] else 1

func scoped() -> bool:
	return input_aim and not third_person and not dead and reload_left <= 0.0 and bool(DB.WEAPONS[weapon]["scope"])

func jump() -> void:
	_jump = true

func reload() -> void:
	var w: Dictionary = DB.WEAPONS[weapon]
	if w["melee"] or reload_left > 0.0 or heal_left > 0.0 or dead:
		return
	if ammo[weapon] >= int(w["mag"]) or reserve[weapon] <= 0:
		return
	reload_left = float(w["reload"]) * (1.0 + (100.0 - body.worst_arm()) / 150.0)
	inspect_left = 0.0
	Sfx.play(w["reload_sound"])

func inspect() -> void:
	if reload_left <= 0.0 and heal_left <= 0.0:
		inspect_left = 2.8

func start_heal(item: String) -> void:
	if dead or heal_left > 0.0 or int(body.items[item]) <= 0:
		return
	heal_item = item
	heal_left = float(BodyState.MEDICINE[item]["time"])
	reload_left = 0.0
	inspect_left = 0.0
	Sfx.play("bandage")

func look(delta_px: Vector2) -> void:
	var k: float = Settings.get_value("sens_ads" if input_aim else "sens")
	yaw -= delta_px.x * 0.0045 * k
	pitch = clampf(pitch - delta_px.y * 0.0045 * k, -1.45, 1.45)

func take_hit(part: String, damage: float, dir: Vector3, _shooter: Node) -> bool:
	if dead or game.god_mode:
		return false
	body.damage(part, damage)
	shake = 1.0 if part == "head" else 0.4
	humanoid.hit_react(dir)
	Sfx.play("hurt", 0.9)
	Input.vibrate_handheld(60)
	if not body.alive():
		_die(dir, part, damage)
		return true
	return false

func _die(dir: Vector3, part: String, damage: float) -> void:
	dead = true
	body.health = 0.0
	input_fire = false
	collision_layer = 0
	set_view(true)
	humanoid.die(dir * (15.0 + damage), part, velocity)
	Sfx.play("fall")
	died.emit()

func _physics_process(delta: float) -> void:
	if dead:
		_place_camera(delta)
		return
	body.tick(delta)
	if not body.alive():
		_die(Vector3(0, 0, 0.3), "torso", 3.0)
		return
	_timers(delta)
	_move(delta)
	_weapon_logic(delta)
	humanoid.rotation.y = 0.0
	rotation.y = yaw
	humanoid.aim_pitch = pitch
	humanoid.move_speed = Vector2(velocity.x, velocity.z).length()
	humanoid.crouching = input_crouch
	humanoid.airborne = not is_on_floor()
	humanoid.limp = 1.0 - body.worst_leg() / 100.0
	_place_camera(delta)
	var busy = 0.0
	if heal_left > 0.0:
		busy = 1.0 - heal_left / float(BodyState.MEDICINE[heal_item]["time"])
	var reload_k = 0.0
	if reload_left > 0.0:
		reload_k = 1.0 - clampf(reload_left / float(DB.WEAPONS[weapon]["reload"]), 0.0, 1.0)
	viewmodel.visible = not third_person and not scoped()
	viewmodel.animate(delta, {
		"aim": input_aim and heal_left <= 0.0 and reload_left <= 0.0 and not DB.WEAPONS[weapon]["melee"],
		"reload": reload_k, "switch": switch_left / 0.45,
		"inspect": 1.0 - inspect_left / 2.8 if inspect_left > 0.0 else 0.0,
		"heal": busy, "healing": heal_left > 0.0, "speed": humanoid.move_speed,
		"sprint": input_sprint and humanoid.move_speed > 5.0,
		"tremor": (100.0 - body.worst_arm()) / 100.0,
	})

func _timers(delta: float) -> void:
	_fire_wait = maxf(0.0, _fire_wait - delta)
	switch_left = maxf(0.0, switch_left - delta)
	inspect_left = maxf(0.0, inspect_left - delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			var n = mini(int(DB.WEAPONS[weapon]["mag"]) - int(ammo[weapon]), int(reserve[weapon]))
			ammo[weapon] += n
			reserve[weapon] -= n
	if heal_left > 0.0:
		heal_left -= delta
		if heal_left <= 0.0:
			body.apply_medicine(heal_item)
			game.message("Применено: " + BodyState.MEDICINE[heal_item]["title"])

func _move(delta: float) -> void:
	_crouch_k = move_toward(_crouch_k, 1.0 if input_crouch else 0.0, delta * 6.0)
	if not input_crouch and _shape.height < 1.75 and test_move(global_transform, Vector3.UP * 0.5):
		input_crouch = true
	_shape.height = lerpf(1.8, 1.25, _crouch_k)
	_cs.position.y = _shape.height * 0.5
	var dir = Basis(Vector3.UP, yaw) * Vector3(input_move.x, 0, input_move.y)
	var forward = input_move.y < -0.6
	var speed = 3.0
	if input_move.length() > 0.55:
		speed = 4.6
	if input_sprint and forward and body.can_sprint():
		speed = 6.6
	if input_crouch:
		speed = 1.7
	if heal_left > 0.0:
		speed = minf(speed, 1.4)
	if input_aim:
		speed *= 0.6
	speed *= body.speed_factor()
	var accel = 14.0 if is_on_floor() else 3.0
	velocity.x = move_toward(velocity.x, dir.x * speed, accel * speed * delta + delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, accel * speed * delta + delta)
	if is_on_floor():
		if _jump and heal_left <= 0.0 and body.worst_leg() > 20.0:
			velocity.y = 4.6
	else:
		velocity.y -= 12.5 * delta
		_fall_speed = minf(_fall_speed, velocity.y)
	_jump = false
	move_and_slide()
	for i in get_slide_collision_count():
		var c = get_slide_collision(i)
		var other = c.get_collider()
		if other is RigidBody3D:
			(other as RigidBody3D).apply_central_impulse(-c.get_normal() * 1.2)
	if is_on_floor() and not _was_on_floor:
		humanoid.land()
		Sfx.play("land")
		if _fall_speed < -8.5:
			var hurt = (-_fall_speed - 8.5) * 9.0
			body.damage("l_leg", hurt)
			body.damage("r_leg", hurt)
			shake = 0.8
		_fall_speed = 0.0
	_was_on_floor = is_on_floor()
	if is_on_floor():
		_step += Vector2(velocity.x, velocity.z).length() * delta
		if _step > 1.8:
			_step = 0.0
			Sfx.play("step_" + _surface(), randf_range(0.9, 1.1))
	if global_position.y < -10.0:
		global_position = game.map.player_spawn

func _surface() -> String:
	for i in get_slide_collision_count():
		var other = get_slide_collision(i).get_collider()
		if other != null and other.has_meta("surface"):
			return other.get_meta("surface")
	return "concrete"

func _weapon_logic(_delta: float) -> void:
	var w: Dictionary = DB.WEAPONS[weapon]
	if not input_fire:
		_fired_latch = false
		return
	inspect_left = 0.0
	if _fire_wait > 0.0 or reload_left > 0.0 or switch_left > 0.0 or heal_left > 0.0:
		return
	if not w["auto"] and _fired_latch:
		return
	if w["two_handed"] and not body.can_use_two_handed():
		set_weapon(loadout[1])
		return
	_fired_latch = true
	if not w["melee"] and ammo[weapon] <= 0:
		Sfx.play("empty")
		_fire_wait = 0.3
		reload()
		return
	_fire_wait = w["interval"]
	shoot()

func shoot() -> void:
	var w: Dictionary = DB.WEAPONS[weapon]
	var spread: float = w["spread_ads"] if input_aim else w["spread_hip"]
	spread *= body.spread_factor()
	if velocity.length() > 1.0:
		spread *= 1.6
	if input_crouch:
		spread *= 0.7
	spread = deg_to_rad(spread)
	var exclude: Array = [get_rid()]
	for h in humanoid.hitboxes:
		exclude.append((h["area"] as Area3D).get_rid())
	var reach: float = w["range"]
	if w["melee"]:
		reach = 2.0 + (2.3 if third_person else 0.0)
	else:
		ammo[weapon] -= 1
	var from = camera.global_position
	var muzzle: Vector3 = viewmodel.muzzle_position() if not third_person else humanoid.bone_world("r_hand")
	for pellet in int(w["pellets"]):
		var dir = -camera.global_transform.basis.z
		dir = (dir + camera.global_transform.basis.x * randfn(0, spread * 0.5)
			+ camera.global_transform.basis.y * randfn(0, spread * 0.5)).normalized()
		var r = Shooting.fire(game, from, dir, reach, w["damage"], self, exclude)
		if not w["melee"]:
			game.fx.tracer(muzzle, r["point"])
		if r["part"] != "" and game.hud != null:
			game.hud.hit_marker(r["part"], r["killed"])
	if not w["melee"]:
		recoil += deg_to_rad(float(w["recoil"]))
		pitch = clampf(pitch + deg_to_rad(float(w["recoil"]) * 0.35), -1.45, 1.45)
		yaw += deg_to_rad(randf_range(-0.3, 0.3) * float(w["recoil"]))
	Sfx.play(w["sound"], float(w["pitch"]) * randf_range(0.97, 1.03))
	viewmodel.kick(w["melee"])

func _place_camera(delta: float) -> void:
	recoil = move_toward(recoil, 0.0, delta * (0.08 + recoil * 8.0))
	shake = move_toward(shake, 0.0, delta * 2.5)
	var b = Basis.from_euler(Vector3(pitch + recoil * 0.6, yaw, 0))
	var eye = global_position + Vector3.UP * eye_height()
	var pos = eye
	if third_person:
		var target = global_position + Vector3.UP * (eye_height() + 0.15)
		if dead and humanoid.ragdoll != null:
			target = (humanoid.ragdoll.bodies["chest"] as RigidBody3D).global_position + Vector3.UP * 0.4
		var wanted = target + b * Vector3(0.55, 0.1, 2.3)
		var q = PhysicsRayQueryParameters3D.create(target, wanted, 1)
		var hit = get_world_3d().direct_space_state.intersect_ray(q)
		pos = wanted
		if not hit.is_empty():
			pos = (hit["position"] as Vector3).move_toward(target, 0.2)
	var jitter = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * shake * 0.06
	camera.global_transform = Transform3D(b, pos + jitter)
	var aim_fov: float = DB.WEAPONS[weapon]["ads_fov"]
	camera.fov = move_toward(camera.fov, aim_fov if input_aim else 74.0, delta * 160.0)
