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

func _tier_rewards(g: Node3D, forge: Node) -> void:
	forge.clear_hand()
	for id in [0,96]:
		forge.grant_card(id)
		check(forge.cards.is_empty() and forge.place_card(id,Vector2.ZERO)=="","invalid tower")
	# All tiers of the same chain must remain separate cards in the same hand.
	for id in [34,58,65,5,11]: forge.grant_card(id)
	hud.refresh()
	check(hud.inventory==[34,58,65,5,11],"higher-tier cards")
	for i in 3:
		check(hud._tower_icon(i)==load("res://assets/forge/%d.webp"%hud.inventory[i]),"tier icon")
		forge.use_slot(i)
		check(g.build.ghost_key.ends_with("/forge/%d"%hud.inventory[i]),"preview exact model")
		g.build.hide_selection()
		check(forge.card_count(hud.inventory[i])==1,"cancelled preview spent a card")
	await capture("tiers")
	var at := Vector2(0,6)
	var sections: float = g.arcade_horde.sections
	forge.select_card(34)
	forge.place(at,0.0)
	var row: Dictionary = g.build.records.values().back()
	check(row.forge_id==34 and row.fusion_depth==1 and forge.card_count(34)==0,"direct tier two")
	g.position_xz = at + Vector2.DOWN*2
	var boost := {"stat":"damage","percent":15}
	forge.grant_boost(boost)
	check(forge.apply_boost(row.id,boost),"boost drawn tower")
	check(not forge.fuse(row.id,58) and forge.card_count(58)==1,"invalid donor preserved")
	check(forge.fuse(row.id,5) and row.forge_id==58 and row.fusion_depth==2,"continue tier three")
	check(forge.fuse(row.id,11) and row.forge_id==65 and row.fusion_depth==3,"continue tier four")
	check(row.boosts.damage==15 and forge.cards==[58,65] and g.arcade_horde.sections==sections,"only ingredients spent")
	g.pitch = .68
	g._update_view(.016,true)
	g._update_hud()
	hud.refresh()
	check(hud._tower_icon(0) is ImageTexture and not hud.matches.has(true),"tier four has no further recipe")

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
	check(forge.starter_id in [1,2,3] and hud.inventory==[forge.starter_id],"one starter")
	forge.clear_hand()
	hud.refresh()
	check(hud.inventory.is_empty() and forge.page_count()==1,"only the two barriers remain")
	await capture("empty")
	forge.grant_card(2)
	forge.grant_boost({"stat":"rate","percent":25})
	forge.grant_card(2)
	forge.grant_card(51)
	forge.grant_boost({"stat":"rate","percent":40})
	var stock: Array = g.experience.boosts
	forge.use_slot(2)
	check(hud.inventory==[2,stock[0],2,51,stock[1]] and hud._active_slot==3,"preserve mixed order and exact duplicate")
	await capture("partial")
	check(forge.place(Vector2(4,4),0.0),"duplicate placement")
	g._update_hud()
	hud.refresh()
	check(hud.inventory==[2,stock[0],51,stock[1]] and forge.card_count(2)==1 and
		g.build.records.size()==1,"remove selected copy, compact other slots")
	for id in RECIPES.BASES:
		forge.grant_card(id)
	hud.refresh()
	for i in range(4,8): check(hud._tower_icon(i) is Texture2D,"tower %d"%hud.inventory[i])
	check(hud.inventory.size()==8 and forge.page_count()==2,"first page")
	check((hud.SLOT.x+hud.GAP)*10-hud.GAP+66<=hud.UI.RIBBON_WIDTH,"compact layout")
	var stable: Array = hud.snapshot
	hud.refresh()
	check(is_same(hud.snapshot,stable),"unchanged refresh rebuilds the ribbon")
	await capture("full")
	forge.turn_page(1)
	check(hud.inventory==[5,11,14,51,66,67],"second page")
	for i in hud.inventory.size(): check(hud._tower_icon(i) is Texture2D,"tower %d"%hud.inventory[i])
	await capture("next")
	forge.grant_card(14,123)
	hud.refresh()
	check(forge.card_count(14)==124 and forge.page_count()==18,"large engineering grant")
	forge.clear_hand()
	forge.grant_card(1,8)
	forge.grant_card(51)
	forge.turn_page(1)
	forge.use_slot(0)
	check(forge.pending.get("id")==51 and forge.pending.get("type")=="turret" and hud._active_slot==1,"elemental selection retained its own ID")
	forge.place(Vector2(-4,4),0.0)
	hud.refresh()
	check(forge.page==0 and forge.page_count()==1 and hud.inventory.size()==8,"last page removed without a gap")
	await _tier_rewards(g,forge)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("INVENTORY RIBBON errors=",errors)
	quit(1 if errors else 0)
