extends RefCounted
## Здоровье по частям тела, кровотечение и лечение.

const PARTS := ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg"]
const TITLES := {"head": "Голова", "torso": "Туловище", "l_arm": "Левая рука", "r_arm": "Правая рука",
	"l_leg": "Левая нога", "r_leg": "Правая нога"}
const MULT := {"head": 3.0, "torso": 1.0, "l_arm": 0.55, "r_arm": 0.55, "l_leg": 0.65, "r_leg": 0.65}
const MEDICINE := {
	"bandage": {"title": "Бинт", "time": 3.0, "health": 10.0, "limbs": 20.0, "stop": 1.0},
	"tourniquet": {"title": "Жгут", "time": 1.5, "health": 0.0, "limbs": 0.0, "stop": 10.0},
	"medkit": {"title": "Аптечка", "time": 5.0, "health": 50.0, "limbs": 35.0, "stop": 1.0},
	"kit": {"title": "Мед. набор", "time": 8.0, "health": 100.0, "limbs": 100.0, "stop": 10.0},
}

var health = 100.0
var parts: Dictionary = {}
var bleeding = 0.0
var items: Dictionary = {}

func _init() -> void:
	reset()

func reset() -> void:
	health = 100.0
	bleeding = 0.0
	for p in PARTS:
		parts[p] = 100.0
	items = {"bandage": 4, "tourniquet": 2, "medkit": 2, "kit": 1}

func alive() -> bool:
	return health > 0.0

func damage(part: String, amount: float) -> void:
	health = maxf(0.0, health - amount * float(MULT[part]))
	parts[part] = maxf(0.0, float(parts[part]) - amount * 1.5)
	bleeding = minf(5.0, bleeding + amount * 0.018)

func tick(delta: float) -> void:
	if bleeding > 0.0 and alive():
		health = maxf(0.0, health - bleeding * delta)
		# Лёгкие раны сворачиваются сами, серьёзные требуют помощи.
		if bleeding < 0.4:
			bleeding = maxf(0.0, bleeding - 0.03 * delta)

func worst_leg() -> float:
	return minf(parts["l_leg"], parts["r_leg"])

func worst_arm() -> float:
	return minf(parts["l_arm"], parts["r_arm"])

func speed_factor() -> float:
	var f = lerpf(0.4, 1.0, worst_leg() / 100.0)
	if float(parts["torso"]) < 35.0:
		f *= 0.85
	return f

func can_sprint() -> bool:
	return worst_leg() > 45.0 and float(parts["torso"]) > 20.0

func spread_factor() -> float:
	return 1.0 + (100.0 - worst_arm()) / 40.0

func can_use_two_handed() -> bool:
	return worst_arm() > 15.0

func apply_medicine(id: String) -> void:
	var m: Dictionary = MEDICINE[id]
	items[id] = int(items[id]) - 1
	health = minf(100.0, health + float(m["health"]))
	bleeding = maxf(0.0, bleeding - float(m["stop"]) * 2.5)
	for p in PARTS:
		parts[p] = minf(100.0, float(parts[p]) + float(m["limbs"]))
