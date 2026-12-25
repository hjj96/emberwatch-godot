extends SceneTree
## --script res://tests/verify_tower_boosts.gd
## EMBERWATCH_CAPTURE_DIR optionally captures the live F menu on Frontier.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const SITE := Vector2(-4,4)
const AIM := SITE + Vector2.DOWN*2
const OTHER := Vector2(0,6)
var g: Node3D
var forge: Node
var menu: Control
var stock: Array[Dictionary]
var rig: Dictionary
var neighbor: Dictionary
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		errors += 1
		push_error("Tower boosts / "+message)
	return ok

func _key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)

func _mouse(code: MouseButton) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = code
		event.pressed = down
		event.position = root.get_visible_rect().get_center()
		root.push_input(event,true)

func _view(pitch := .68, yaw := 0.0) -> void:
	g.position_xz = AIM
	g.pitch = pitch
	g.yaw = yaw
	g.message_until = g.now
	g._update_view(.016,true)
	g._update_hud()

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	g.set_process_unhandled_input(false)
	await process_frame
	await RenderingServer.frame_post_draw
	var file := dir.path_join("boost-"+tag+".png")
	_check(root.get_texture().get_image().save_png(file)==OK,"save "+tag)
	g.set_process_unhandled_input(true)

func _ground() -> bool:
	for id in RECIPES.BASES: forge.grant_card(id,5)
	for pair in [["damage",15],["damage",15],["rate",35],["range",65],
			["damage",12],["rate",100],["range",200]]:
		stock.append({"stat":pair[0],"percent":pair[1]})
	_view()
	var token: String = forge.place_card(1,SITE)
	if not _check(token!="","deploy first ballista"): return false
	rig = g.build.records[token]
	_view(.53,-PI*.5)
	_key(KEY_F)
	if not _check(menu.opened and menu.target_id=="" and menu.keys==RECIPES.BASES and
			menu.boost_cards.is_empty() and menu.page_count()==1,"boost offered on bare ground"): return false
	var zoom: float = g.distance
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(menu.page==0 and g.distance==zoom,"single-page wheel zoomed")
	_key(KEY_1)
	if not _check(not menu.opened and g.build.ghost.visible and forge.pending.id==1 and
			g.build.records.size()==1 and forge.card_count(1)==4,"preview without spending"): return false
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(not menu.opened and not paused and stock.size()==7 and
			g.build.records.size()==2 and forge.card_count(1)==3,"place only the selected tower"): return false
	neighbor = g.build.records.values().back()
	return _check(neighbor.forge_id==1 and Vector2(neighbor.x,neighbor.z)==OTHER,"second ballista")

func _open() -> bool:
	_view()
	_key(KEY_F)
	return _check(menu.opened and menu.target_id==rig.id and menu.page==0 and
		menu.keys==RECIPES.BASES and menu.page_count()==2 and not paused,"open on the original tower")

func _pages() -> void:
	if not _open(): return
	var zoom: float = g.distance
	var elapsed: float = g.siege.elapsed
	g.tick(.05,Vector2.ZERO)
	_view()
	_check(g.siege.elapsed>elapsed and menu.opened,"menu froze the wave")
	_check(menu.boost_cards.size()==6 and menu._quantities==[2,1,1,1,1,1] and
		is_same(menu.boost_cards[0],stock[0]),"group identical cards without copying")
	await _capture("first")
	_key(KEY_PAGEDOWN)
	_check(menu.page==1 and not paused,"PageDown")
	_key(KEY_PAGEUP)
	_check(menu.page==0,"PageUp")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(menu.page==1 and g.distance==zoom,"wheel down changed zoom")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(menu.page==0 and g.distance==zoom,"wheel up changed zoom")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_key(KEY_8)
	_check(menu.opened and menu.page==1 and stock.size()==7 and g.build.selected=="" and
		g.distance==zoom and not paused,"empty digit leaked through the menu")
	await _capture("next")
	_key(KEY_ESCAPE)
	_check(not paused and not menu.opened and not g.pause_menu.opened,"Esc leaked to pause")
	if not _open(): return
	_key(KEY_PAGEDOWN)
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(not menu.opened and stock.size()==7 and not paused,"cancel spent a card")

func _reject() -> void:
	var card := stock[0]
	var hp: int = rig.hp
	rig.hp = 0
	_check(not forge.apply_boost(rig.id,card),"dead tower accepted a card")
	rig.hp = hp
	g.position_xz = SITE + Vector2.DOWN*(g.build.SERVICE_RANGE+.01)
	_check(not forge.apply_boost(rig.id,card),"out-of-range tower accepted a card")
	if not _open(): return
	_key(KEY_PAGEDOWN)
	# The player shifted aim after the last HUD update. No input may be
	# redirected to the other ballista or to the construction ribbon.
	g.position_xz = OTHER + Vector2.DOWN*2
	g._update_view(.016,true)
	_key(KEY_1)
	_check(not menu.opened and g.build.selected=="" and stock.size()==7 and is_same(stock[0],card) and
		rig.get("boosts",{}).is_empty() and neighbor.get("boosts",{}).is_empty(),"stale target redirected input")

func _apply() -> void:
	if not _open(): return
	var hand: Dictionary = forge.hand.duplicate()
	var coins: float = g.progress.coins
	var first := stock[0]
	var duplicate_card := stock[1]
	_key(KEY_PAGEDOWN)
	_key(KEY_1)
	if not _check(not menu.opened and not paused and stock.size()==6 and is_same(stock[0],duplicate_card) and
			rig.get("boosts",{})=={"damage":15} and forge.hand==hand,"consume exactly one of two equal cards"): return
	_check(not forge.apply_boost(rig.id,first) and not forge.apply_boost(rig.id,duplicate_card.duplicate()) and
		stock.size()==6 and is_same(stock[0],duplicate_card) and rig.boosts.damage==15,"stale or copied card spent its twin")
	# After each successful choice the next card slides into slot two.
	for stat in ["rate","range"]:
		if not _open(): return
		_key(KEY_PAGEDOWN)
		_key(KEY_2)
		_check(not menu.opened and rig.boosts.has(stat),"select "+stat)
	if not _open(): return
	_key(KEY_PAGEDOWN)
	await _capture("after")
	_key(KEY_2)
	var expected := {"damage":27,"rate":35,"range":65}
	_check(stock.size()==3 and rig.boosts==expected and forge.hand==hand and
		neighbor.get("boosts",{}).is_empty(),"boosts must accumulate on one ballista only")
	for stat in expected:
		_check(is_equal_approx(g.build.upgrades.run_multiplier(rig,stat),1.0+expected[stat]*.01) and
			g.build.upgrades.run_multiplier(neighbor,stat)==1.0,"isolated "+stat+" multiplier")
	if not _open(): return
	_key(KEY_1)
	hand.B -= 1
	_check(not menu.opened and rig.forge_id==16 and rig.boosts==expected and stock.size()==3 and
		forge.hand==hand and neighbor.forge_id==1 and neighbor.get("boosts",{}).is_empty() and
		g.progress.coins==coins and g.build.selected=="","fusion changed boosts, inventory or neighbor")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.distance = 5.2
	forge = g.battle_forge
	forge.hand.clear() # Start with exactly five of each type in _ground.
	menu = g.fusion
	stock = g.experience.boosts
	if _ground() and _check(g.siege.begin(),"start wave"):
		await _pages()
		if errors==0: _reject()
		if errors==0: await _apply()
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("TOWER BOOSTS Frontier errors=",errors)
	quit(1 if errors else 0)
