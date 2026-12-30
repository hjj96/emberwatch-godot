extends RefCounted
## One sampled view of the fight. Advice refers to an existing order, never
## to a hypothetical route or to an enemy that is merely nearby.
const LANG = preload("res://scenes/language.gd")
const SIDES = preload("res://scenes/raid_forest.gd").SIDES
const NAMES := ["Север","Запад","Восток","Юг"]
const BOSS := {
	"B01-gorr":"Горр Крушитель","B02-matriarch":"Мать выводка",
	"B03-lich":"Костяной царь","B04-crab":"Краб-бастион",
	"B05-elder":"Ярость рощи","B06-eclipse":"Владычица затмения",
	"B07-kraken":"Кракен глубин","B08-minotaur":"Хозяин лабиринта",
	"B09-glacier":"Живой ледник","B10-dragon":"Пожиратель солнца",
}
const CREATURES := {
	"01-drummer":"Барабанщик", "02-horn":"Горнист",
	"03-sapper":"Подкопщик", "04-trapper":"Ловчий",
	"05-cook":"Смоловар", "06-climber":"Стенолаз",
	"07-ironmaw":"Железная Пасть", "08-reaver":"Серпорез",
	"09-abyss":"Око Бездны", "10-troll":"Двуглавый тролль",
	"11-stinger":"Аметистовое жало", "12-hexer":"Осколочный король",
	"13-stump":"Пень-кулачник", "14-toad":"Ядовитая утроба",
	"15-cap":"Мухомор-капкан", "16-snail":"Ползучая крепость",
	"17-serpent":"Речной клыкач", "18-briar":"Шипоцвет",
	"19-hornet":"Шершень-клинок", "20-gargoyle":"Гаргулья бастиона",
	"21-wyvern":"Алая виверна", "22-moth":"Ночной ужас",
	"23-ray":"Грозовой скат", "24-bomber":"Небесный подрывник",
	"25-wraith":"Фонарщик курганов", "26-mimic":"Сундук-мимик",
	"27-reaper":"Костяной жнец", "28-bell":"Набат",
	"29-ram":"Рогатый таран", "30-kiln":"Живая топка",
	"31-mummy":"Мумия скарабея", "32-banshee":"Банши",
	"33-draugr":"Драугр", "34-skull":"Черепный огонь",
	"35-casket":"Бродячий гроб", "36-vampire":"Граф Ночи",
	"37-glacier":"Ледолом", "38-magma":"Лавовый голем",
	"39-oak":"Дубовый страж", "40-sand":"Песчаный вихрь",
	"41-copper":"Медный боксёр", "42-church":"Живой бастион",
	"43-pyro":"Пиромант", "44-frost":"Дева стужи",
	"45-necro":"Некромант", "46-storm":"Громовержец",
	"47-plague":"Чумной алхимик", "48-time":"Хрономант",
	"49-hydra":"Трёхглавая гидра", "50-worm":"Тоннельный червь",
	"51-cyclops":"Циклоп-тюремщик", "52-slime":"Могильный слизень",
	"53-imp":"Бесёнок", "54-gorgon":"Горгона",
	"55-grinder":"Стальная пила", "56-ballista":"Паук-баллиста",
	"57-cauldron":"Ведьмин котёл", "58-book":"Гримуар",
	"59-flail":"Беглый кистень", "60-throne":"Проклятый трон",
}
const WINDOW := 1.5
const BURST := 3
const COOLDOWN := 3.0
var priority := {}
var tower_orders := {}
var alive := 0
var incoming := false
var camp_target := false
var hero_target := false
var _deaths := [[],[],[],[]]
var pulse := {}
var _next := 0.0

static func side(at: Vector2) -> int:
	if absf(at.x)>absf(at.y): return 1 if at.x<0 else 2
	return 0 if at.y<0 else 3

static func road(index: int) -> String:
	return LANG.t(NAMES[index])

# Only count deaths outside the actual camera. Keep a bounded rolling
# window per road, with one shared cooldown so the map stays readable.
func defeated(g: Node3D, foe: Dictionary) -> void:
	if not foe.has("at") or not is_instance_valid(g.cam): return
	var at: Vector2=foe.at
	var point:=Vector3(at.x,g.ground(at)+foe.get("lift",0.)+.7,at.y)
	if g.cam.is_position_in_frustum(point): return
	# Defeat is reported once when the final member falls.
	record(side(at),g.now,foe.get("initial_units",1))

func record(index: int, now: float, count:=1) -> void:
	if not pulse.is_empty() and now-pulse.time<WINDOW and index==pulse.side:
		pulse.count+=count
		return
	if now<_next: return
	var times: Array=_deaths[index]
	while not times.is_empty() and now-times.front()>WINDOW: times.pop_front()
	for i in count: times.append(now)
	if times.size()<BURST: return
	pulse={"side":index,"count":times.size(),"time":now}
	_next=now+COOLDOWN
	for events: Array in _deaths: events.clear()

static func ordered_target(foe: Dictionary) -> String:
	# A new wind-up takes precedence over a remembered path to a tower.
	if foe.has("hero_swing") or foe.has("bow_order"): return ""
	if foe.has("ranged_order"): return foe.ranged_order.get("target","")
	if foe.has("hex_order"): return foe.hex_order.get("wall",{}).get("id","")
	if foe.has("throw_order"): return foe.throw_order.get("wall",{}).get("id","")
	if foe.has("heavy_order"):
		if foe.heavy_order.get("target","")=="hearth": return "hearth"
		return foe.heavy_order.get("panel",{}).get("id","")
	if foe.has("wall_order"): return foe.wall_order.get("target","")
	return foe.get("siege_target","")

func sample(g: Node3D) -> void:
	var raid: Node3D=g.siege
	var previous:=priority
	priority={}
	tower_orders.clear()
	camp_target=false
	hero_target=false
	alive=0
	if not pulse.is_empty() and g.now-pulse.time>=WINDOW: pulse={}
	incoming=not (raid.archers.shots.is_empty() and raid.throwers.shots.is_empty() and raid.hexes.shots.is_empty() and raid.ranged.shots.is_empty() and raid.ranged.poison.is_empty())
	var best := -INF
	for foe: Dictionary in raid.enemies:
		if foe.hp<=0 or foe.get("lab",false): continue
		alive+=int(foe.get("units",1))
		var at: Vector2=foe.at
		if not camp_target and g.hearth_call.in_reach(foe,Vector2.ZERO): camp_target=true
		if not hero_target and g.hearth_call.in_reach(foe,g.position_xz): hero_target=true
		var id:=ordered_target(foe)
		if id.is_empty(): continue
		var hearth:=id=="hearth"
		var target: Dictionary=g.build.records.get(id,{})
		if hearth:
			if raid.fire<=0: continue
		elif target.get("hp",0)<=0: continue
		var site:=Vector2.ZERO if hearth else Vector2(target.x,target.z)
		var striking:=foe.has("heavy_order") or foe.has("wall_order") or foe.has("ranged_order") \
			or foe.has("hex_order") or foe.has("throw_order")
		if striking and not hearth and target.type in g.arcade_horde.ARTILLERY:
			tower_orders[id] = true
		var score:=float(foe.get("threat",1))*2.0 + (12.0 if striking else 0.0)
		score+=24.0 if hearth else 10.0*(1.0-float(target.hp)/maxf(1,target.max_hp))
		score-=.35*site.distance_to(at)
		# Avoid flickering between equally dangerous neighbours in a crowd.
		if foe.id==previous.get("id","") and id==previous.get("target",""): score+=1.0
		if score<=best: continue
		best=score
		var name:=LANG.t("Костёр") if hearth else LANG.t("Стена") if target.type=="wall" else LANG.t("Башня")
		priority={"id":foe.id,"at":at,"target":id,"site":site,"side":side(at if hearth else site),
			"enemy":_attacker(foe),"building":name}

static func _attacker(foe: Dictionary) -> String:
	if foe.get("warlord",false): return LANG.t("Вождь")
	var skin: String=foe.get("bestiary","")
	if foe.get("threat",1)==6: return LANG.t(BOSS.get(skin,"Босс"))
	if CREATURES.has(skin): return LANG.t(CREATURES[skin])
	if foe.get("family","")=="guardian": return LANG.t("Страж")
	return LANG.t("Тяжёлый враг") if foe.get("threat",1)>=4 else LANG.t("Враг")
