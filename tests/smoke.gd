extends Node
## Автопроверка механик без экрана. Код выхода 1, если что-то не работает.

const Game := preload("res://scripts/game.gd")
const Shooting := preload("res://scripts/shooting.gd")

var failures = 0

func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	var game = Game.new()
	add_child(game)
	await frames(30)
	var player = game.player
	check(player.is_on_floor(), "игрок стоит на полу")
	check(game.bots.size() == 6, "на полигоне 6 ботов")

	var bot = game.spawn_bot("static", Vector3(0, 0.1, 20))
	await frames(10)
	var head: Vector3 = bot.humanoid.bone_world("head").lerp(bot.humanoid.bone_world("head_end"), 0.5)
	var foot: Vector3 = bot.humanoid.bone_world("l_foot")
	check(head.y > 1.4 and head.y < 2.0, "голова на высоте %.2f м" % head.y)
	check(foot.y < 0.35, "стопа на высоте %.2f м" % foot.y)
	var from = Vector3(head.x, head.y, 23)
	var exclude: Array = [player.get_rid()]
	for h in player.humanoid.hitboxes:
		exclude.append(h["area"].get_rid())
	var r = Shooting.fire(game, from, (head - from).normalized(), 50.0, 10.0, player, exclude)
	check(r["part"] == "head", "луч в голову даёт попадание в голову (%s)" % r["part"])

	for part in ["torso", "l_arm", "r_arm", "l_leg", "r_leg"]:
		bot.body.reset()
		bot.take_hit(part, 20.0, Vector3(0, 0, -1), player)
		check(bot.body.parts[part] < 100.0, "урон по части " + part)
	bot.body.reset()
	bot.body.damage("l_leg", 70.0)
	check(bot.body.speed_factor() < 0.8 and not bot.body.can_sprint(), "раненая нога замедляет и запрещает бег")
	bot.body.reset()
	bot.body.damage("r_arm", 40.0)
	check(bot.body.spread_factor() > 1.5, "раненая рука увеличивает разброс")

	player.body.damage("torso", 40.0)
	check(player.body.bleeding > 0.0, "есть кровотечение")
	player.start_heal("medkit")
	await frames(330)
	check(player.body.bleeding == 0.0 and player.body.items["medkit"] == 1, "аптечка применяется по времени")

	var ammo: int = player.ammo["ak47"]
	player.shoot()
	check(player.ammo["ak47"] == ammo - 1, "выстрел тратит патрон")
	player.reload()
	await frames(180)
	check(player.ammo["ak47"] == 30, "перезарядка")
	for id in ["pistol", "knife", "ak47"]:
		player.set_weapon(id)
		await frames(35)
		check(player.weapon == id, "смена оружия на " + id)

	var broken = []
	for id in player.DB.ORDER:
		player.set_weapon(id, true)
		await frames(2)
		var before_ammo: int = player.ammo[id]
		player.shoot()
		if player.weapon != id or (id != "knife" and player.ammo[id] >= before_ammo):
			broken.append(id)
	check(broken.is_empty(), "всё оружие берётся и стреляет %s" % str(broken))
	player.set_weapon("ak47", true)

	var start: Vector3 = player.global_position
	player.input_move = Vector2(0, -1)
	await frames(60)
	player.input_move = Vector2.ZERO
	check(player.global_position.distance_to(start) > 2.0, "игрок ходит")
	player.input_crouch = true
	await frames(30)
	check(player.eye_height() < 1.2, "приседание")
	player.input_crouch = false
	await frames(30)
	player.jump()
	await frames(10)
	check(not player.is_on_floor(), "прыжок")
	await frames(90)

	bot.take_hit("head", 100.0, Vector3(0, 0, -1), player)
	check(bot.dead, "бот погибает")
	await frames(240)
	var ok = true
	var top = -100.0
	var low = 100.0
	for body in bot.humanoid.ragdoll.bodies.values():
		var p: Vector3 = body.global_position
		ok = ok and p.is_finite()
		top = maxf(top, p.y)
		low = minf(low, p.y)
	check(ok and top < 1.0 and low > -0.3, "ragdoll упал и не провалился (%.2f..%.2f)" % [low, top])
	game.queue_free()
	await frames(5)

	var war = Game.new()
	war.map_id = "warehouse"
	war.training = false
	add_child(war)
	await frames(20)
	var path = NavigationServer3D.map_get_path(war.get_world_3d().navigation_map,
		war.map.player_spawn, Vector3(-20, 0.1, -26), true)
	check(path.size() > 1, "навигационная сетка построена")
	var before = []
	for b in war.bots:
		before.append(b.global_position)
	await frames(900)
	var moved = 0
	for i in before.size():
		if war.bots[i].global_position.distance_to(before[i]) > 1.0:
			moved += 1
	check(moved >= 2, "боты передвигаются (%d)" % moved)
	war.player.global_position = war.bots[0].global_position - war.bots[0].global_transform.basis.z * 5.0
	var hp: float = war.player.body.health
	war.bots[0].take_hit("torso", 1.0, Vector3.FORWARD, war.player)
	await frames(600)
	check(war.player.body.health < hp, "боты стреляют и попадают")
	print("Провалов: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
