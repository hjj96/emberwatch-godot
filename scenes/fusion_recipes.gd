extends RefCounted
## Each result has exactly one path. The first ingredient is on the field,
## the second is a card. The book and gameplay share this directed graph.
const MAX_STEPS := 3
const BASES := [1, 2, 3, 4, 5, 11, 14, 51]
const PAIRS := {
	6: [1, 14], # Баллиста с молнией
	7: [1, 11], # Баллиста с огнём
	8: [2, 4], # Катапульта с ядом
	9: [2, 5], # Катапульта с магией
	10: [2, 14], # Катапульта с молнией
	12: [3, 4], # Пушка с ядом
	13: [3, 5], # Пушка с магией
	15: [3, 11], # Пушка с огнём
	16: [1, 1], # Скорострел
	17: [7, 1], # Огненная мельница
	18: [4, 1], # Зубья гадюки
	19: [6, 14], # Башня Теслы
	20: [5, 1], # Вороны Одина
	21: [2, 2], # Скальный исполин
	22: [11, 2], # Метеорит
	23: [8, 1], # Болотный улей
	24: [9, 14], # Смерч
	25: [2, 3], # Пороховая праща
	26: [3, 3], # Пулемёт
	27: [15, 11], # Смоляная струя
	28: [12, 2], # Ядовитая мортира
	29: [3, 1], # Сигнальные ракеты
	30: [13, 5], # Пушка разлома
	31: [16, 14], # Громовая стрела
	32: [17, 11], # Колесо Сурта
	33: [18, 4], # Змеиное гнездо
	34: [5, 5], # Башня вёльвы
	35: [22, 11], # Метеоритный дождь
	36: [8, 4], # Моровой котёл
	37: [25, 3], # Бомба ярла
	38: [21, 5], # Межевой камень
	39: [14, 3], # Грозовой пулемёт
	40: [26, 4], # Ядовитый пулемёт
	41: [15, 3], # Пасть дракона
	42: [12, 4], # Царь-отрава
	43: [33, 5], # Змей Мидгарда
	44: [34, 14], # Врата Биврёста
	45: [37, 5], # Бумнарёк
	46: [24, 14], # Око бури
	47: [41, 3], # Три пасти
	48: [40, 14], # Зелёный гром
	49: [23, 51], # Дозорная ель
	50: [29, 11], # Огни Асгарда
	52: [2, 51], # Катапульта с заморозкой
	53: [3, 51], # Пушка с заморозкой
	54: [51, 1], # Клыки зимы
	55: [52, 2], # Ледяной хребет
	56: [53, 51], # Снежный ком
	57: [35, 2], # Вулкан
	58: [34, 5], # Башня Одина
	59: [13, 3], # Чёрная дыра
	60: [13, 51], # Похититель времени
	61: [38, 14], # Мьёльнир
	62: [55, 3], # Ледяной драккар
	63: [59, 2], # Рог Хеймдалля
	64: [36, 2], # Кракен
	65: [58, 11], # Фенрир
}

static func is_tower(id: int) -> bool:
	return id in BASES or PAIRS.has(id)

# A drawn tower uses the same chassis as one assembled on the field.
static func family(card: int) -> String:
	var path := chain(card)
	if path.is_empty(): return ""
	match path.front():
		1, 4, 5, 51: return "turret"
		2, 11: return "catapult"
		3, 14: return "cannon"
	return ""

static func chain(id: int) -> Array[int]:
	var path: Array[int] = [id]
	while id not in BASES:
		if not PAIRS.has(id) or path.size() > MAX_STEPS: return []
		id = PAIRS[id][0]
		path.push_front(id)
	return path

static func result(installed: int, card: int) -> int:
	if card not in BASES: return 0
	for id in PAIRS:
		if PAIRS[id][0] == installed and PAIRS[id][1] == card: return id
	return 0
