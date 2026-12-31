extends SceneTree
## Exhaust the complete field recipe graph. The book, live hand and models
## must agree, including invalid pairings and terminal towers.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const PATH = preload("res://scenes/reward_path.gd")
const SITE := Vector2(-4,4)
var errors := 0
var g: Node3D
var forge: Node

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		errors += 1
		push_error(message)
	return ok

func _key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(dir.path_join("recipe-"+tag+".png"))==OK, "capture "+tag)

func _book() -> void:
	var opening: Dictionary = forge.hand.duplicate()
	_key(KEY_TAB)
	var book: Control = forge.workbench
	if not _check(paused and is_instance_valid(book),"open book"): return
	_check(book._visible_ids.size()==95 and book._tiles.size()==95,"all recipes available in empty run")
	for id in range(1,96):
		book.select_tower(id)
		_check(book.active==id and book._icons[id] is Texture2D, "book illustration %d" % id)
		if id in [16,32,45,48,52,64,65,66,67,86,94,95]:
			await process_frame
			await _capture(str(id))
	book._preview.pressed.emit()
	_check(is_instance_valid(book._stage) and paused,"existing attack preview")
	for frame in 6: await process_frame
	await _capture("attack")
	_key(KEY_ESCAPE)
	_check(paused and book.visible and not is_instance_valid(book._stage),"return to book")
	for depth in 4:
		book._filters[depth+1].pressed.emit()
		_check(book._visible_ids.size()==[10,40,30,15][depth], "depth filter %d" % depth)
		for id in book._visible_ids:
			_check(RECIPES.chain(id).size()==depth+1, "wrong depth %d" % id)
	book.select_tower(1)
	_check(book.active==1 and book._visible_ids.size()==95,"follow link across filters")
	_key(KEY_ESCAPE)
	_check(not paused and not is_instance_valid(forge.workbench) and forge.hand==opening and not g.pause_menu.opened,"close book without spending")
	await process_frame

func _pinned_route() -> void:
	var xp: Node = g.experience
	forge.clear_hand()
	var book := preload("res://scenes/recipe_book.gd").new()
	root.add_child(book)
	book.select_tower(95)
	book._cycle(1)
	_check(book._route==[67,84,93,95],"alternate Phoenix route")
	book._pin()
	book.queue_free()
	await process_frame
	_key(KEY_TAB)
	forge.workbench._goal.pressed.emit()
	_check(forge.workbench._route==PATH.pinned and xp.path.goal()==95,"main menu wish visible in the run")
	_key(KEY_TAB)
	var offer: Array[Dictionary]=[PATH.tower_card(1),PATH.tower_card(19),{"stat":"walls","count":20},{"stat":"range","percent":35}]
	var others := offer.slice(1).duplicate(true)
	for i in 4: xp.path.guide(forge,offer,50)
	_check(offer[0].tower==67 and offer.slice(1)==others,"wish replaces only a basic slot")
	xp.pending=1
	xp.choices.assign([PATH.tower_card(67),PATH.tower_card(14),PATH.tower_card(5),PATH.tower_card(11)])
	xp.overlay.present()
	var cards: Array=xp.overlay.cards
	_check(cards[0].for_goal and not cards[1].for_goal,"highlight the starting tower")
	xp.choose(0)
	_check(not cards[0].for_goal and cards[1].for_goal,"first pick updates the next ingredient")
	xp.choose(1)
	_check(not paused and xp.path.needed(forge)==5,"second pick advances the route")
	var token: String=forge.place_card(67,SITE)
	if _check(token!="" and forge.fuse(token,14),"install the tuning fork"):
		forge.grant_card(5)
		forge.grant_card(11)
		_check(xp.path.needed(forge)==0 and forge.fuse(token,5) and forge.fuse(token,11),"finish a pinned alternate route")
		_check(xp.path.summary(forge).contains("4/4"),"show completed wish")
		g.build.records[token].node.queue_free()
		g.build.records.erase(token)
		g.build.invalidate_index()
	_key(KEY_TAB)
	forge.workbench._goal.pressed.emit()
	forge.workbench._pin()
	_check(xp.path.goal()==0,"unpin route")
	_key(KEY_TAB)
	forge.clear_hand()
	forge.grant_card(1)
	_check(PATH.progress(forge,[1,16,31,65]).need==1,"a single card cannot pay for two steps")
	await process_frame

func _all_pairs() -> void:
	var accepted := 0
	var rejected := 0
	var counts := {}
	var sections: float = g.arcade_horde.sections
	for id in range(1,96):
		var path := RECIPES.chain(id)
		if not _check(not path.is_empty() and path.front() in RECIPES.BASES and path.back()==id and path.size()<=4, "unreachable %d" % id): continue
		var token: String = forge.place_card(path.front(), SITE)
		if not _check(token!="","deploy start %d" % id): continue
		var rig: Dictionary = g.build.records[token]
		rig.hp -= 3
		var hp: int = rig.hp
		for next in path.slice(1):
			var donor: int = RECIPES.PAIRS[next][1]
			var model: Node3D = rig.node
			var before: Dictionary = forge.hand.duplicate()
			before[forge.card_key(donor)] -= 1
			_check(forge.fuse(token,donor) and rig.node!=model and rig.forge_id==next and rig.hp==hp and forge.hand==before, "live recipe %d" % next)
		_check(rig.forge_id==id and rig.fusion_depth==path.size()-1 and rig.forge_spares=="", "loadout %d" % id)
		_check(id<=3 or forge.combat.ATTACKS.has(id),"missing attack %d" % id)
		for card in range(1,96):
			var result := RECIPES.result(id,card)
			_check(forge.compatible(rig,card)==(result!=0),"hotbar compatibility %d + %d"%[id,card])
			if result:
				accepted += 1
				counts[id] = counts.get(id,0)+1
				_check(RECIPES.ingredient(id,result)==card and path.size()<4 and RECIPES.chain(result).size()==path.size()+1 and RECIPES.family(result)==RECIPES.family(id),"bad transition")
				continue
			var before: Dictionary = forge.hand.duplicate()
			var model: Node3D = rig.node
			_check(not forge.fuse(token,card) and g.message=="Такого слияния не существует" and forge.hand==before and rig.node==model and rig.forge_id==id and rig.hp==hp, "rejected %d + %d" % [id,card])
			rejected += 1
		if id in RECIPES.EXTRA:
			var preview: Control = g.experience.overlay.fusion
			var catalog: Dictionary = forge.combat.rules.catalog
			var ingredient: int = RECIPES.EXTRA[id][0]
			var output: int = RECIPES.EXTRA[id][1]
			var info := {"result":output,"warning":false,"effect":catalog[output].role}
			preview.present(catalog,info)
			info.installed=id
			preview.present(catalog,info)
			_check(preview.recipe=="%s  +  %s"%[catalog[id].name,catalog[ingredient].name],"alternative preview %d" % id)
			preview.hide()
			_check(forge.fuse(token,ingredient) and rig.forge_id==output,"live alternative %d" % id)
			_check(g.arcade_horde.record.recipe(catalog,output).begins_with(catalog[id].name+" + "),"alternative report %d" % id)
		g.build.records.erase(token)
		g.build.invalidate_index()
		rig.node.queue_free()
		if id%8==0: await process_frame
	for id in range(1,96): _check(counts.has(id)==(RECIPES.chain(id).size()<4),"missing or extra continuation %d" % id)
	_check(accepted==116 and rejected==8909 and g.arcade_horde.sections==sections,"pair coverage or stock changed")
	print("RECIPES live results=95 allowed=",accepted," denied=",rejected)

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	forge = g.battle_forge
	g.position_xz = SITE + Vector2.DOWN*2
	g.pitch = .68
	g.yaw = 0.0
	g.distance = 5.2
	g._update_view(.016,true)
	g._update_hud()
	await _book()
	await _pinned_route()
	forge.clear_hand()
	for id in range(1,96): forge.grant_card(id,100)
	_check(g.build_slot_price(1)=="Карта ×99+" and forge.base_count("turret")==100,"large hand")
	await _all_pairs()
	var token: String = forge.place_card(1,SITE)
	g.message_until = g.now
	g._update_hud()
	var index: int = forge.cards.rfind(95)
	forge.turn_page(floori(float(index)/8))
	_check(g.field_hud.inventory[index%8]==95 and g.build.focused_id==token,"full field inventory")
	await _capture("inventory")
	var phoenixes: int = forge.card_count(95)
	_key(forge.HOTKEYS[index%8])
	_check(g.build.records[token].forge_id==1 and forge.card_count(95)==phoenixes and g.message==forge.NO_FUSION,"unlisted pair on last page")
	_key(KEY_TAB)
	_check(paused and forge.workbench.active==1 and not forge.fuse(token,1),"book isolates field actions")
	_key(KEY_TAB)
	_check(forge.fuse(token,11),"add fire after book")
	g._update_hud()
	_key(KEY_TAB)
	_check(forge.workbench.active==7,"book opens to aimed tower")
	_key(KEY_TAB)
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("XP RECIPE BOOK errors=",errors)
	quit(1 if errors else 0)
