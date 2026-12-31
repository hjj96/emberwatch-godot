extends RefCounted
## Single-use effects of a successful fusion. A kit deployed directly from
## the hand never gets these charges. An idle tower keeps its charge.
const LANG = preload("res://scenes/language.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const BALANCE = preload("res://scenes/forge_balance.gd")
const MAX_CONTACTS := 10
const VOLLEY_MULTIPLIER := 1.5

static func detail(id: int) -> String:
	match id:
		32: return LANG.t("Огненное кольцо обжигает отряд")
		43: return LANG.t("Ядовитые петли замедляют врагов")
		45: return LANG.t("Взрыв разбрасывает врагов")
		46: return LANG.t("Вихрь стягивает врагов к центру")
		47: return LANG.t("Тройное пламя ослабляет и замедляет")
		48: return LANG.t("Разряд отравляет, яд удваивает удар")
		49: return LANG.t("Корни удерживают отряд на месте")
		57: return LANG.t("Извержение оглушает и ослабляет")
		61: return LANG.t("Молнии оглушают отряд")
		62: return LANG.t("Ледяной след замораживает врагов")
		63: return LANG.t("Ударная волна рассекает строй")
		64: return LANG.t("Щупальца хватают и держат врагов")
		65: return LANG.t("Затмение бьёт вдвое сильнее по раненым")
		94: return LANG.t("Прилив отбрасывает отряд")
		95: return LANG.t("Огненная волна накрывает дорогу")
	match RECIPES.chain(id).size():
		2: return LANG.t("Сразу готова к выстрелу")
		3:
			if id in BALANCE.FIRE or id in BALANCE.ICE:
				return LANG.t("Первый залп · +50% к длительности")
			return LANG.t("Первый залп · +50% к урону")
	return ""

static func trigger(game: Node3D, rig: Dictionary) -> void:
	# Neither the old gun's reload nor its boss-induced delay applies to
	# a new model. Tower targeting and active boss stuns still apply.
	rig.erase("last_shot")
	rig.erase("boss_reload_shot")
	rig.erase("boss_reload_lag")
	match rig.fusion_depth:
		2: rig.fusion_volley = true
		3:
			var combat: Node3D = game.battle_forge.combat
			var target: Dictionary = {}
			if game.siege.phase=="wave" and game.siege.boss_combat.rate(rig)>0:
				target = combat._target(rig,rig.forge_id)
			if target.is_empty():
				rig.fusion_burst = true
			else:
				release(combat,rig,target)

# Aim along the first valid firing lane, or centre on the focus for a
# radial cast. Cap the number of formations struck even in a dense horde.
static func release(combat: Node3D, rig: Dictionary, focus: Dictionary) -> void:
	var id: int = rig.forge_id
	var origin := Vector2(rig.x,rig.z)
	var aim: Vector2 = focus.at
	var direction := origin.direction_to(aim)
	var line := id in [47,62,63,64,65,95]
	var radius := 2.75 if line else 4.5
	var tone: Color = combat.RESONANCE.tone(id) if id>=94 else combat.fx._tint(id,Color("72daff"))
	var shot := {"id":id,"source":rig.id,"origin":origin,"aim":aim,"direction":direction,
		"branch":rig.get("branch",""),"revision":rig.revision,"combined":true,"mode":"fusion",
		"damage_scale":combat.g.build.upgrades.damage_multiplier(rig),"extra":"",
		"target":focus,"radius":radius,"tone":tone}
	var pack: Array[Dictionary]
	if line:
		shot.aim = origin+direction*combat.reach(rig,id)
		pack = combat._strip(shot)
	else:
		pack = combat._circle(shot,aim,radius)
	pack.sort_custom(func(a,b): return aim.distance_squared_to(a.at)<aim.distance_squared_to(b.at))
	if pack.size()>MAX_CONTACTS: pack.resize(MAX_CONTACTS)
	if id in BALANCE.FIRE:
		shot.support_minimum = BALANCE.support_minimum(id,rig.get("boosts",{}))
		shot.duration_bonus = 1.5
	if combat.fx.visible_fx: _draw(combat,shot,pack)
	var power: int = combat.shot_power(id,shot.branch)
	for foe in pack:
		_hit(combat,shot,foe,power)
	combat.g.events.append({"kind":"forgeImpact","tower":id,"mode":"fusion","phase":"burst",
		"source":rig.id,"hits":pack.size(),"at":aim,"origin":origin,"branch":shot.branch})

static func _hit(combat: Node3D, shot: Dictionary, foe: Dictionary, power: int) -> void:
	var rune := ""
	match shot.id:
		32,47,57,95: rune = "F"
		43,64: rune = "Y"
		46,61: rune = "L"
		48:
			if foe.get("forge_poison",0.0)>combat.battle.elapsed: power *= 2
			rune = "Y"
		65:
			if foe.hp<foe.max_hp: power *= 2
	combat._hurt(shot,foe,power,rune,is_same(foe,shot.target))
	if foe.hp<=0 or foe.family in ["champion","flyer"]: return
	var at: Vector2 = foe.at
	match shot.id:
		43,47: combat._slow(foe,2.5)
		45:
			var out := Vector2(shot.aim).direction_to(at)
			if out.is_zero_approx(): out = shot.direction
			combat._move(foe,out*3.0,.4)
		46: combat._move(foe,shot.aim-at,.6)
		49: combat._stun(foe,2.0)
		57: combat._stun(foe,1.0)
		61: combat._stun(foe,1.5)
		62:
			combat._ice(foe,2.5,65)
			combat._stun(foe,.75)
		63: combat._lift(shot,foe)
		64:
			var center := Geometry2D.get_closest_point_to_segment(at,shot.origin,shot.aim)
			combat._move(foe,center-at,1.8)
		94: combat._move(foe,shot.direction*4.0,.4)

static func _draw(combat: Node3D, shot: Dictionary, pack: Array[Dictionary]) -> void:
	var fx: Node3D = combat.fx
	var aim: Vector2 = shot.aim
	match shot.id:
		43,48,61:
			var from: Vector3 = combat._world(shot.origin,1.8)
			for foe in pack:
				var to: Vector3 = combat.battle.arcade_volley.aim_point(foe,.85)
				if shot.id==61: from = to+Vector3.UP*6
				fx.beam(from,to,shot.tone,.14,.46,shot)
				from = to
		45: fx.mushroom(aim,shot.radius,shot.tone,shot)
		47:
			for head in 3:
				var ray := shot.duplicate()
				ray.head_index = head
				ray.draw = "hydra"
				ray.aim = aim + Vector2(shot.direction).orthogonal()*(head-1)*1.6
				fx.line_attack(ray)
		62,95:
			shot.draw = "ridge" if shot.id==62 else "hydra"
			fx.line_attack(shot)
			if shot.id==95:
				var phoenix := shot.duplicate()
				phoenix.aim = shot.target.at
				phoenix.pack = pack
				phoenix.step = 1
				fx.resonance_area(phoenix)
		63,64,65: fx.warning(shot.origin,aim,shot.tone,.14,shot.id,shot)
		94:
			shot.pack = pack
			shot.step = 0
			fx.resonance_area(shot)
		_: fx.burst(aim,shot.radius,shot.tone,true,shot)
