extends SceneTree
## Set EMBERWATCH_CAPTURE_DIR and use --resolution 1280x720 to save each layout.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
var errors := 0
var hud: Control

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error("Inventory ribbon / " + message)

func capture(tag: String) -> void:
	await process_frame
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(dir.path_join("ribbon-"+tag+".png"))==OK,"save "+tag)
	print("RIBBON ",tag," ",image.get_size())

func run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g: Node3D = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.tick(.1,Vector2.ZERO)
	g.position_xz = Vector2(4,9.3)
	g.yaw = 0.0
	g.pitch = .43
	g._update_view(.025,true)
	g.message_until = g.now
	g._update_hud()
	hud = g.field_hud
	var forge: Node = g.battle_forge
	hud.refresh()
	check(forge.starter_id in [1,2,3] and hud.inventory.size()==1 and hud.inventory.get(forge.starter_id)==1,"one starter")
	forge.hand.clear()
	forge.grant_card(2,3)
	forge.grant_card(51)
	g.experience.boosts.append({"stat":"rate","percent":24})
	g.experience.boosts.append({"stat":"rate","percent":39})
	g.select_build_slot(3)
	g.build.preview()
	g._update_hud()
	hud.refresh()
	check(hud.inventory=={2:3,51:1,"rate":2} and hud._active_id==2,"partial hand, selected catapult")
	await capture("partial")
	g.build.hide_selection()
	g.message_until = g.now
	g._update_hud()
	for id in RECIPES.BASES:
		forge.grant_card(id,123 if id==14 else 1)
	g.experience.boosts.append({"stat":"range","percent":60})
	g.experience.boosts.append({"stat":"damage","percent":20})
	hud.refresh()
	check(hud.inventory.size()==11 and hud.inventory.keys().slice(-3)==["damage","rate","range"],"all tower and boost families")
	for id in RECIPES.BASES:
		check(hud.inventory.get(id)==forge.card_count(id) and hud._icons[id] is Texture2D,"tower %d"%id)
	check(hud._active_id==0 and (hud.SLOT.x+hud.GAP)*hud.inventory.size()-hud.GAP<=hud.UI.RIBBON_WIDTH,"compact layout")
	var stable: Array = hud.snapshot
	hud.refresh()
	check(is_same(hud.snapshot,stable),"unchanged refresh rebuilds the ribbon")
	await capture("full")
	forge.grant_card(14,1000000)
	hud.refresh()
	check(hud.inventory[14]==1000123,"large stack count")
	await process_frame
	forge.select_card(51)
	hud.refresh()
	check(hud._active_id==51 and forge.pending.type=="turret","elemental selection retained its own ID")
	g.build.hide_selection()
	# Spent tower keys remain in the hand with count zero.
	for key in forge.hand: forge.hand[key]=0
	g.experience.boosts.pop_front()
	hud.refresh()
	check(hud.inventory=={"damage":1,"rate":1,"range":1},"boost stacks with no towers")
	g.experience.boosts.clear()
	hud.refresh()
	check(hud.inventory.is_empty(),"zero stacks remained visible")
	await capture("empty")
	fort._leave_live()
	await process_frame
	print("INVENTORY RIBBON errors=",errors)
	quit(1 if errors else 0)
