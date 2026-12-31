extends RefCounted
## Each row is a complete Frontier progression, from the card to level V.
## The first weapon determines the building chassis for the whole line.
const MAX_LEVEL := 5
const LINES := [
	[1,16,6,31,89],   # Баллиста
	[2,21,38,90,61],  # Катапульта
	[3,26,39,40,48],  # Пушка
	[4,18,23,33,43],  # Баллиста с ядом
	[5,20,34,58,65],  # Баллиста с магией
	[11,7,17,22,35],  # Катапульта с огнём
	[14,10,19,24,46], # Пушка с молнией
	[51,54,52,55,56], # Баллиста с заморозкой
	[66,76,69,73,32], # Дискомёт
	[67,77,86,80,63], # Боевой колокол
	[15,27,41,47,57], # Пушка с огнём
	[53,75,85,60,62], # Пушка с заморозкой
	[8,12,28,42,64],  # Катапульта с ядом
	[9,13,30,44,59],  # Катапульта с магией
	[68,72,74,87,94], # Гарпун
	[71,81,36,88,49], # Мухоловка
	[78,84,93,50,95], # Боевая лира
	[79,82,83,91,92], # Барабан набега
	[70,29,25,37,45], # Шипастая мина
]
const BASES := [1,2,3,4,5,11,14,51,66,67,15,53,8,9,68,71,78,79,70]

static func line(id: int) -> Array:
	for path: Array in LINES:
		if id in path: return path
	return []

static func level(id: int) -> int:
	return line(id).find(id)+1

static func next(id: int) -> int:
	var path := line(id)
	var index := path.find(id)+1
	return path[index] if index < path.size() else 0

static func is_tower(id: int) -> bool:
	return not line(id).is_empty()

static func family(id: int) -> String:
	var path := line(id)
	if path.is_empty(): return ""
	match path[0]:
		1,4,5,51,66,68,71,70: return "turret"
		2,8,9,11: return "catapult"
		3,14,15,53,67,78,79: return "cannon"
	return ""
