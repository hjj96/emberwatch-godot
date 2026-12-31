extends RefCounted
## Local playtest tools; never serialised. Inject actors using the real siege rigs.
const LANG = preload("res://scenes/language.gd")
const FOES:=["Рядовой","Вожак","Метатель","Маг","Скелет","Паук","Летучая мышь"]
const POINTS:=["Вокруг героя","Перед героем","Из северного леса","Из западного леса","Из восточного леса","Из южного леса"]
const LIMIT:=preload("res://scenes/arcade_pressure.gd").MAX_ENEMIES
const NAMES:={"tower_level":"Уровень башни","sections":"Секции стен","wood":"Дерево","stone":"Камень","shard":"Осколки","bolts":"Болты","firebolts":"Огненные болты","repair":"Набор для ремонта","upgradeTurret":"Комплект усиления","slingstones":"Снаряды","acorns":"Жёлуди","deck":"Настил","stairs":"Лестница","spring":"Пружина","lobber":"Метатель","cannonballs":"Ядра","boulders":"Валуны","support":"Опора"}
var g:Node3D
var sequence:=0
var hero_speed:=1.0
var orc_speed:=1.0
var monster_speed:=1.0
var hero_mass:=1.0
var orc_mass:=1.0
var knockback:=1.0
var weighted:=false
var base_speeds:={}
var edited:=false

func setup(live:Node3D)->void:
	g=live
	for key in g.siege.db.stats: base_speeds[key]=float(g.siege.db.stats[key].speed)

func physics(key:String,value:float)->void:
	if not is_finite(value): return
	match key:
		"hero_speed": hero_speed=clampf(value,.25,3.)
		"orc_speed":
			orc_speed=clampf(value,.25,3.)
			# Native and script movement both read this session's shared stats dictionary.
			for key_name in ["runner","orc","champion","mage"]:
				if base_speeds.has(key_name): g.siege.db.stats[key_name].speed=base_speeds[key_name]*orc_speed
		"monster_speed":
			monster_speed=clampf(value,.25,3.)
			for key_name in ["bone","brute","flyer"]:
				if base_speeds.has(key_name): g.siege.db.stats[key_name].speed=base_speeds[key_name]*monster_speed
		"hero_mass": hero_mass=clampf(value,.25,4.)
		"orc_mass": orc_mass=clampf(value,.25,4.)
		"knockback": knockback=clampf(value,0.,3.)
		_: return
	weighted=not is_equal_approx(orc_mass,1.) or not is_equal_approx(hero_mass,1.)
	edited=true

func reset_physics()->void:
	for key in ["hero_speed","orc_speed","monster_speed","hero_mass","orc_mass","knockback"]: physics(key,1.)

func mass(kind:int,actor:Dictionary)->float:
	if kind==1: return hero_mass
	if kind==0 and is_orc(actor): return orc_mass
	return 1.

func is_orc(foe:Dictionary)->bool:
	return String(foe.get("family","")) in ["runner","orc","champion","mage"]

func impact(foe:Dictionary)->float:
	return clampf(knockback/(orc_mass if is_orc(foe) else 1.),0.,6.)

func supply_keys()->Array:
	var keys:Array=["sections","tower_level"]
	for k in g.stock: keys.append("stock:"+str(k))
	for k in g.bag: keys.append("bag:"+str(k))
	for k in g.build.items: keys.append("item:"+str(k))
	return keys

func supply_name(key:String)->String:
	var id:=key.get_slice(":",1) if ":" in key else key
	var prefix:Dictionary={"stock":LANG.t("Склад"),"bag":LANG.t("Сумка"),"item":LANG.t("Снаряжение")}
	var label:=LANG.t(NAMES.get(id,g.build.NAMES.get(id,id)))
	return str(prefix[key.get_slice(":",0)])+" · "+label if ":" in key else label

func grant(key:String,count:int)->int:
	if count<=0 or not key in supply_keys(): return 0
	if key=="tower_level":
		var cards:=mini(count,9999)
		for i in cards: g.battle_forge.grant_boost({"stat":"level"})
		edited=true
		return cards
	var old:int
	if key=="sections":
		var credit:=mini(clampi(count,1,9999),maxi(0,99999-g.arcade_horde.sections))
		g.arcade_horde.grant_sections(credit)
		edited=true
		return credit
	var table:Dictionary=g.stock if key.begins_with("stock:") else g.bag if key.begins_with("bag:") else g.build.items
	var id:=key.get_slice(":",1)
	old=int(table[id])
	var add:=mini(clampi(count,1,9999),maxi(0,99999-old))
	if add>0:
		table[id]=old+add
		edited=true
	return add

func spawn(kind:int,point:int,count:int)->int:
	if g.arcade_horde.break_left>0: return 0
	if kind<0 or kind>=FOES.size() or point<0 or point>=POINTS.size() or count<1 or not g.siege.phase in ["prep","wave"]: return 0
	var n:=mini(clampi(count,1,100),maxi(0,LIMIT-g.siege.enemies.size()))
	if n<=0: return 0
	# Validate positions before starting a wave; no state change on failure.
	var batch:Array=[]
	var edge:=float(g.data.meta.limit)-1.
	for j in n:
		var serial:=sequence+j
		var portal:=clampi(point-2,0,g.data.meta.portals.size()-1)
		var center:Vector2=g.position_xz
		var dist:=5.+float(j%5)*.8
		if point==1: center+=Vector2.UP.rotated(-g.visual_yaw)*7.;dist=2.+.45*float(j%7)
		if point>=2:
			var p:Dictionary=g.data.meta.portals[portal]
			center=Vector2(p.x,p.z);dist=1.5+float(j%5)*.85
		var at:=Vector2.INF
		for attempt in 24:
			var theta:=float(serial+attempt*7)*2.399963
			var pos:Vector2=(center+Vector2.from_angle(theta)*(dist+.18*attempt)).clamp(Vector2.ONE*-edge,Vector2.ONE*edge)
			if not g._blocked(pos,pos,0.,.65,"",false):
				at=pos
				break
		if not at.is_finite(): continue
		var tag:=sequence+j+1
		var entry:Dictionary={"type":"runner","portal":portal,"x":at.x,"z":at.y,"rank":tag,"lab_tag":tag,"lab_scatter":true}
		match kind:
			1: entry.type="champion"
			2: entry.thrower=true;entry.palette="Ash"
			3: entry.mage=true
			4: entry.bone=true
			5: entry.type="brute"
			6: entry.type="flyer"
		batch.append(entry)
	if batch.is_empty(): return 0
	if g.siege.phase=="prep" and not g.siege.begin(): return 0
	var previous:int=g.siege.enemies.size()
	for entry in batch: g.siege._spawn(entry)
	sequence+=n
	edited=true
	return g.siege.enemies.size()-previous

func clear_spawns()->int:
	var count:=0
	for i in range(g.siege.enemies.size()-1,-1,-1):
		var foe:Dictionary=g.siege.enemies[i]
		if not foe.get("lab",false): continue
		foe.hp=0
		if is_instance_valid(foe.node): foe.node.queue_free()
		g.siege.enemies.remove_at(i)
		count+=1
	return count

func heal()->void:
	if g.hp<=0: g._revive_hero(false)
	g.hp=g.hero_kit.max_health()
	if g.siege.phase in ["wave","prep","rehearsal"]:
		var arcade: Node=g.get("arcade_horde")
		g.siege.fire=int(arcade.CAMP_MAX) if is_instance_valid(arcade) else int(g.siege.campaign.maxFire)
	edited=true
