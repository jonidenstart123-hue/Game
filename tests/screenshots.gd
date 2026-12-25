extends Node
## Снимки экрана для проверки картинки (запускается под xvfb).

const Main := preload("res://scripts/main.gd")

var main: Node

func shot(shot_name: String, wait: int = 20) -> void:
	for i in wait:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/screens/%s.png" % shot_name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("res://build/screens")
	main = Main.new()
	add_child(main)
	await shot("01_menu")
	main.start("training", true)
	await shot("02_training", 40)
	for id in ["pistol", "knife"]:
		main.game.player.set_weapon(id, true)
		await shot("03_" + id)
	main.game.player.set_weapon("ak47", true)
	main.game.player.set_view(true)
	await shot("04_third_person", 40)
	main.game.player.set_view(false)
	var bot: Node = main.game.spawn_bot("static", main.game.player.global_position + Vector3(0, 0, -3.5))
	await shot("05_bot", 30)
	bot.die(Vector3(0.3, 0.2, -1), "torso", 30.0)
	main.game.player.pitch = -0.35
	await shot("06_ragdoll", 120)
	main.stop()
	main.start("warehouse", false)
	await shot("07_warehouse", 60)
	get_tree().quit()
