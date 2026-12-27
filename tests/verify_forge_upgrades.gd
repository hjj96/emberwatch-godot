extends SceneTree
## Both branches across all catalogue models and field fusions.
const AIM = preload("res://tests/aim_fixture.gd")
const MAIN = preload("res://scenes/main_mode.gd")
const PATTERNS := 98 # 95 towers and three alternate attacks
const BRANCHES := ["control","power"]
var errors:=PackedStringArray()
var contexts:=0
var count:=0
var g:Node3D
var forge:Node
var rig:Dictionary
var location:=Vector2(4,4)

func _initialize() -> void:
	_run.call_deferred()

func _check(condition:bool,what:String) -> void:
	if condition:return
	var label:="%s / %s / %s / %s"%[g.map_id,"arcade" if g.arcade_horde else "normal",rig.get("forge_id","?"),what]
	errors.append(label)
	push_error(label)

func _run() -> void:
	var game:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	for map in [MAIN.MAP_ID]:
		for mode in [MAIN.ID]:
			game._open_live(map,mode)
			g=game.session
			g.updating=false
			g._set_play_focus(true)
			g.position_xz=Vector2(2,4)
			forge=g.battle_forge
			g.siege.wave=4
			g.progress.camp_level=3
			g.stock.merge({"wood":10000,"stone":10000,"shard":10000},true)
			var start:=count
			_check(forge.combat.rules.patterns.size()==PATTERNS,"incomplete recipe catalogue")
			for pattern in forge.combat.rules.patterns:
				var layout:String=pattern.row.grid.replace("*","P")
				for branch in BRANCHES:
					_try_branch(layout,pattern.row.id,pattern.alternate,branch)
				if count%16==0:await process_frame
			_check(count-start==PATTERNS*BRANCHES.size(),"missing upgrade branches")
			_spacing()
			_adjacent_upgrades(game)
			_base_cards()
			contexts+=1
			game._leave_live()
			await process_frame
	print("FORGE ECONOMY contexts=",contexts," upgrades=",count," errors=",errors.size())
	quit(0 if errors.is_empty() and contexts==1 else 1)

func _deploy(layout:String,id:int,alt:=false) -> bool:
	var key := preload("res://tests/fusion_fixture.gd").deploy(forge,id,location,alt)
	if key.is_empty():
		_check(false,"fusion "+str(id))
		return false
	_check(not g.build.records.is_empty(),"placement")
	if g.build.records.is_empty():return false
	rig=g.build.records.values()[0]
	if layout == "...PB....":
		rig.forge_board = layout
		rig.forge_spares = forge.combat._spares(rig)
	_check(rig.forge_id==id and rig.forge_alternate==alt,"scheme")
	return true

func _retire() -> void:
	forge.combat.reset()
	for item in g.build.records.values(): item.node.queue_free()
	g.build.records.clear()
	g.build.invalidate_index()
	g.build.hide_selection()

func _buy(branch:String) -> bool:
	return g.arcade_horde.upgrade(branch) if g.arcade_horde else g.build.upgrades.buy(branch)

func _aim(at:Vector2,yaw:=0.0,pitch:=.68) -> void:
	g.position_xz=at
	g.yaw=yaw
	g.pitch=pitch
	g._update_view(.025,true)
	g._update_hud()

func _try_branch(layout:String,id:int,alt:bool,branch:String) -> void:
	if not _deploy(layout,id,alt):return
	var info:Dictionary=g.build.upgrades.offer(rig,branch)
	var price:=int(g.arcade_horde.UPGRADE[rig.type]) if g.arcade_horde else int(info.late)
	var original:Dictionary=g.stock.duplicate()
	g.progress.coins=price-1
	_aim(Vector2(rig.x,rig.z)+Vector2.DOWN*2)
	_check(g.build.focused_id==rig.id,"wrong upgrade target")
	_check(not _buy(branch) and g.progress.coins==price-1 and g.stock==original and rig.get("branch","")=="","insufficient funds")
	g.progress.coins=price+30
	g._update_hud()
	var hint:String=g.crosshair.hint.get_parsed_text()
	_check(g.crosshair.hint.visible and hint.begins_with(forge._rig_name(rig)) and
		not hint.contains("Z") and not hint.contains("X") and not hint.contains("монет"),"unexpected upgrade details in focus")
	_check(_buy(branch) and g.progress.coins==30 and rig.branch==branch,"charged once")
	var applied:Dictionary=g.stock.duplicate()
	for key in info.cost:
		_check(applied[key]==original[key]-(0 if g.arcade_horde else int(info.cost[key])),"wrong material bill")
	var part:Node3D=rig.node.find_child("Upgrade_"+branch+"*",true,false)
	_check(is_instance_valid(part) and part.visible,"missing branch visual")
	_check(not _buy("power" if branch=="control" else "control") and g.progress.coins==30 and g.stock==applied,"second charge")
	if id>3:
		var cycle:float=forge.combat.ATTACKS[id][2]
		_check(is_equal_approx(forge.combat._cooldown(rig,id),cycle*(.89 if branch=="control" else 1.0)),"interval")
	if id==4:
		forge.grant_card(1)
		_check(forge.fuse(rig.id,1) and rig.forge_id==18 and rig.branch==branch and rig.node.find_child("Upgrade_"+branch+"*",true,false).visible,"fusion keeps upgrades")
		_check(g.progress.coins==30 and g.stock==applied,"refit duplicated payment")
	count+=1
	_retire()

func _spacing() -> void:
	if not _deploy(".Y..B....",4):return
	forge.grant_card(4)
	var before: Dictionary = forge.hand.duplicate()
	var key: String = forge.place_card(4,Vector2(6,4))
	_check(g.build.records.size()==1 and key=="" and forge.hand==before,"overlap charged or accepted")
	_check(forge.swing_clear({"x":8,"z":4},4),"free clearance")
	_retire()

func _adjacent_upgrades(game:Node3D) -> void:
	var mode:Node=g.arcade_horde
	var other:=location+Vector2.RIGHT*4
	var midpoint:=(location+other)*.5+Vector2.DOWN*1.5
	g.position_xz=midpoint
	g.progress.coins=100
	forge.clear_hand()
	forge.grant_base("turret",2)
	var left:String=forge.place_base("turret",location)
	var right:String=forge.place_base("turret",other)
	_check(forge.base_count("turret")==0 and g.progress.coins==100,"adjacent towers used incorrect payment")
	_check(left!="" and right!="","place adjacent ballistas")
	if left=="" or right=="":
		_retire()
		return
	var before:float=g.progress.coins
	_aim(midpoint)
	_check(g.build.focused_id=="" and not g.crosshair.hint.visible,"gap should not offer upgrades")
	game._live_key(g,KEY_Z)
	game._live_key(g,KEY_X)
	_check(g.progress.coins==before and not g.build.records[left].has("branch") and
		not g.build.records[right].has("branch"),"upgrade through empty space")
	for i in 2:
		# Stand closer to the unselected gun, then aim at the farther one.
		var hero:=midpoint+Vector2.RIGHT*(.35 if i==0 else -.35)
		var target:=location if i==0 else other
		var delta:=target-hero
		var expected:=left if i==0 else right
		var branch:="power" if i==0 else "control"
		_aim(hero,-atan2(delta.x,-delta.y),atan2(1.6,delta.length()))
		_check(g.build.focused_id==expected,"did not aim at farther ballista")
		game._live_key(g,KEY_Z if i==0 else KEY_X)
		_check(g.build.records[expected].get("branch","")==branch and
			g.progress.coins==before-(i+1)*mode.UPGRADE.turret,"wrong targeted upgrade or charge")
	_check(g.build.records[left].get("branch","")=="power" and g.build.records[right].get("branch","")=="control",
		"adjacent upgrades did not remain independent")
	_retire()

func _base_cards() -> void:
	if not _deploy("...PB....",1):return
	_check(rig.forge_spares=="P","spare missing")
	g.siege.begin()
	g.siege._spawn({"portal":0,"type":"orc","x":9.0,"z":4.0,"hp":1000})
	var foe:Dictionary=g.siege.enemies.back()
	_check(AIM.face(rig,foe),"aim before spare shot")
	g.siege._shot(rig,foe,false)
	if g.arcade_horde:
		for i in 16:g.siege.arcade_volley.tick(.025)
	_check(foe.hp==971,"expected 29 damage from a powered bolt")
	g.siege._spawn({"portal":0,"type":"orc","x":9.7,"z":4.0,"hp":1000})
	var secondary:Dictionary=g.siege.enemies.back()
	forge.bolt_contact("K",foe,location,36)
	_check(secondary.hp<1000,"K splash missing")
	_retire()
