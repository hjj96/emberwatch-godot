extends Node3D
## Camp upgrades and shared purse. Campaign v430 awards coins directly in
## nights I–III, then uses physical coin piles.
const LANG = preload("res://scenes/language.gd")
const COIN_LIMIT := 96
var game: Node3D
var camp_level := 1
var coins := 0.0 # Half coins from dismantling are exact. All purchase prices remain whole.
var piles: Array = []
var rules: Dictionary
var coin_mesh: CylinderMesh

func setup(live: Node3D) -> void:
	game=live
	rules=JSON.parse_string(FileAccess.get_file_as_string("res://data/rune-v430.json"))
	if DisplayServer.get_name()!="headless":
		coin_mesh=CylinderMesh.new()
		coin_mesh.top_radius=.16
		coin_mesh.bottom_radius=.16
		coin_mesh.height=.048
		coin_mesh.radial_segments=12
		var gold := StandardMaterial3D.new()
		gold.albedo_color=Color("#efb640")
		gold.metallic=.47
		gold.roughness=.38
		coin_mesh.material=gold

func camp_hint() -> String:
	if game.siege.phase!="prep" or game.position_xz.length()>4.4:
		return ""
	var quote: Dictionary=rules.camp.get(str(camp_level+1),{})
	if quote.is_empty(): return ""
	var ready:=coins>=int(quote.coins) and bool(game.build._affords(quote))
	var unlock:=LANG.t("откроет Мьёльнир") if camp_level==1 else LANG.t("+45 к здоровью костра")
	if ready: return LANG.t("P · Улучшить костёр (%s)")%unlock
	return LANG.t("Костёр: дерево %d / камень %d / монеты %d")%[quote.wood,quote.stone,quote.coins]

func buy_camp() -> bool:
	if game.siege.phase!="prep" or game.position_xz.length()>4.4:
		game._say(LANG.t("Костёр улучшается рядом с ним между волнами"))
		return false
	var quote: Dictionary=rules.camp.get(str(camp_level+1),{})
	if quote.is_empty():
		game._say(LANG.t("Костёр уже на максимальном уровне"))
		return false
	if coins<int(quote.coins) or not game.build._affords(quote):
		game._say(LANG.t("Костёр: %d дерева, %d камня, %d монет")%[quote.wood,quote.stone,quote.coins])
		return false
	game.build._apply_cost(quote)
	coins-=int(quote.coins)
	camp_level+=1
	game.siege.fire=mini(int(game.siege.campaign.maxFire),int(game.siege.fire)+45)
	game.events.append({"kind":"campUpgrade","level":camp_level,"cost":quote})
	game._say(LANG.t("Костёр II: открыт Мьёльнир. После первой волны нажми 5 у верстака") if camp_level==2 else LANG.t("Костёр III"))
	return true

func award(foe: Dictionary) -> void:
	if foe.get("shard",false): game.bag.shard+=1
	var value := 5 if foe.type=="champion" else 1
	if game.siege.wave<4:
		coins+=value
		return
	var at: Vector2=foe.at
	var gap := INF
	var nearest := {}
	for pile in piles:
		var distance := at.distance_squared_to(pile.at)
		if distance<gap:
			gap=distance
			nearest=pile
	if not nearest.is_empty() and (gap<=1.05*1.05 or piles.size()>=COIN_LIMIT):
		nearest.value+=value
		return
	var node: MeshInstance3D
	if coin_mesh:
		node=MeshInstance3D.new()
		node.mesh=coin_mesh
		add_child(node)
		node.position=Vector3(at.x,game.ground(at)+.22,at.y)
		node.rotation.x=PI*.5
	piles.append({"at":at,"value":value,"born":game.now,"node":node})

func _pickup(pile: Dictionary) -> void:
	coins+=int(pile.value)
	game.events.append({"kind":"coinPickup","value":pile.value,"cash":coins,"at":pile.at})
	if is_instance_valid(pile.node):
		var node: Node3D=pile.node
		var end: Vector2=game.position_xz
		var rise := create_tween().set_parallel(true)
		rise.tween_property(node,"position",Vector3(end.x,game.ground(end)+1.15,end.y),.16)
		rise.tween_property(node,"scale",Vector3.ONE*.2,.16)
		rise.chain().tween_callback(node.queue_free)

func tick(dt: float) -> void:
	for i in range(piles.size()-1,-1,-1):
		var pile: Dictionary=piles[i]
		var at: Vector2=pile.at
		var age: float=game.now-float(pile.born)
		if age>=.27 and game.air<.77 and game.position_xz.distance_squared_to(at)<1.3*1.3 and game.siege._line_clear(game.position_xz,at,"",.31):
			_pickup(pile)
			piles.remove_at(i)
		elif is_instance_valid(pile.node):
			var node: Node3D=pile.node
			node.position.y=game.ground(at)+.22+.062*sin(age*4.4)+maxf(0.0,sin(age/.27*PI))*.46*float(age<.27)
			node.rotation.y+=dt*3.1
