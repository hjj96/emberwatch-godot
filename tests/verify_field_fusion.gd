extends SceneTree
## Exercise the paused result picker with real inputs, cards and deployed rigs.
const SITE := Vector2(-4,4)
const OTHER := Vector2(0,6)
var errors := 0
var g: Node3D
var forge: Node

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> bool:
	if not ok:
		errors+=1
		push_error("Field fusion / "+why)
	return ok

func _key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func _click(row: Control) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = row.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func _open() -> Control:
	g.position_xz = SITE+Vector2.DOWN*2
	g.pitch = .68
	g.yaw = 0
	g.distance = 5.2
	g._update_view(.016,true)
	g._update_hud()
	_key(KEY_C)
	_check(paused and is_instance_valid(forge.workbench),"C did not pause on a focused tower")
	return forge.workbench

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(dir.path_join("fusion-menu-"+tag+".png"))==OK,"save menu")

func _place(id: int, at: Vector2) -> Dictionary:
	forge.grant_card(id)
	var key: String = forge.place_card(id,at)
	_check(key!="","placement "+str(id)+" "+g.message)
	return g.build.records.get(key,{})

func _field() -> void:
	var keep := _place(1,SITE)
	var donor := _place(1,OTHER)
	if keep.is_empty() or donor.is_empty(): return
	keep.branch = "control"
	keep.boosts = {"damage":50,"rate":20,"range":170,"size":80}
	donor.boosts = {"damage":40,"rate":80,"range":70,"size":60}
	donor.hp = int(donor.max_hp*.5)
	var expected := {"damage":90,"rate":55,"range":200,"size":100}
	var site: Vector3 = keep.node.global_position
	var initial_hp: int = donor.hp
	forge.grant_card(2,8)
	forge.grant_card(1,2)
	forge.grant_card(11)
	var cards: Array = forge.cards.duplicate()
	var sections: float = g.arcade_horde.sections
	_check(not forge.fuse_rigs(keep.id,keep.id),"same rig used twice")
	g.build.blueprints["blocked"] = {"id":"blocked","type":"turret","x":keep.x+1,"z":keep.z}
	_check(not forge.fuse_rigs(keep.id,donor.id) and donor.hp==initial_hp,"ignored other neighbour")
	g.build.blueprints.erase("blocked")
	var menu := _open()
	if not menu: return
	_check(menu.results.count(16)==1 and menu.sources[16].size()==2 and menu.results.has(7),"result grouping")
	_check(menu.choice().slot==8 and menu.choice().result==16,"card from next page")
	_check(not forge.fuse_rigs(keep.id,donor.id),"allowed fusion on pause")
	_key(KEY_DOWN)
	_check(menu.choice().result==7 and menu.model.current==7 and menu.role.text.contains("Без урона") and menu.boosts.text.contains("Длительность"),"preview selection")
	_key(KEY_UP)
	_key(KEY_RIGHT)
	_key(KEY_F3)
	_key(KEY_3)
	_check(paused and not g.engineering.opened and keep.forge_id==1 and forge.cards==cards,"input leaked")
	_check(menu.choice().donor==donor.id and menu.choice().hp==initial_hp and menu.choice().boosts==expected,"field preview")
	await process_frame
	await process_frame
	for row: Control in menu.rows.get_children():
		for label in row.find_children("*","Label",true,false):
			_check(row.get_global_rect().encloses(label.get_global_rect()),"label outside result row")
	if DisplayServer.get_name()!="headless": _check(g.lens.focus==0.0,"fusion picker blurred the selected towers")
	await _capture("field")
	_key(KEY_ESCAPE)
	_check(not paused and donor.hp==initial_hp and forge.cards==cards,"escape spent stock")
	menu = _open()
	if not menu: return
	_key(KEY_RIGHT)
	donor.revision+=1
	_key(KEY_ENTER)
	_check(not paused and keep.forge_id==1 and donor.hp==initial_hp and forge.cards==cards,"changed donor consumed")
	menu = _open()
	if not menu: return
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	_check(not paused and keep.node.global_position.is_equal_approx(site) and keep.forge_id==16 and keep.branch=="control","position or branch lost")
	_check(keep.hp==initial_hp and keep.boosts==expected and forge.cards==cards,"unexpected repair, boost or cost")
	_check(donor.hp==0 and not donor.node.visible and not forge.fuse_rigs(keep.id,donor.id),"repeat donor")
	g.now+=.7
	g.arcade_horde.tick()
	_check(not g.build.records.has(donor.id) and sections==g.arcade_horde.sections,"refund or stale donor")
	forge.clear_hand()
	menu = _open()
	if not menu: return
	_check(menu.confirm.disabled,"missing ingredient")
	_key(KEY_ENTER)
	_check(paused and keep.forge_id==16,"empty hand spent")
	_key(KEY_C)
	forge.grant_card(2,8)
	forge.grant_card(14)
	menu = _open()
	if not menu: return
	await process_frame
	await process_frame
	await _capture("card")
	_click(menu.rows.get_child(0))
	_check(not paused and keep.forge_id==31 and forge.cards.size()==8 and forge.card_count(14)==0,"one click on a card")
	_check(keep.hp==initial_hp and keep.boosts==expected,"card lost inherited bonuses")

func _reverse() -> void:
	var keep := _place(14,SITE)
	var donor := _place(31,OTHER)
	if keep.is_empty() or donor.is_empty(): return
	var menu := _open()
	if not menu: return
	_check(menu.choice().result==65 and menu.choice().donor==donor.id,"reverse recipe missing")
	await _capture("iv")
	_key(KEY_ENTER)
	_check(keep.forge_id==65 and keep.type=="turret" and keep.max_hp==g.build.SPECS.turret[0],"reverse chassis")
	_check(donor.hp==0 and keep.fusion_depth==3,"IV from two deployed weapons")
	_key(KEY_C)
	_check(not paused and not is_instance_valid(forge.workbench),"opened empty IV picker")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	for scenario in [_field,_reverse]:
		fort._open_live()
		g = fort.session
		g.set_physics_process(false)
		g._set_play_focus(true)
		forge = g.battle_forge
		g.position_xz = SITE+Vector2.DOWN*2
		forge.clear_hand()
		await scenario.call()
		if paused: forge.close()
		fort._leave_live()
		await process_frame
	fort.queue_free()
	await process_frame
	print("FIELD FUSION Frontier errors=",errors)
	quit(1 if errors else 0)
