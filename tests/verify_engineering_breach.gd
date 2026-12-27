extends SceneTree
var bad:=0
func check(v:bool,n:String) -> void:
	if not v: bad+=1;push_error(n)
func _initialize()->void: _run.call_deferred()
func press_f3()->void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.physical_keycode=KEY_F3
		event.pressed=down
		root.push_input(event,true)

func _run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort);await process_frame
	var id:=preload("res://scenes/main_mode.gd").MAP_ID
	fort.menu.mode_buttons.arcade_horde.pressed.emit()
	var old:Node3D=fort.session
	old._set_play_focus(true)
	check(old.map_id==id,id+" wrong entry map")
	var panel:Control=old.engineering
	press_f3()
	check(panel.opened and paused,id+" F3 opens engineering panel")
	panel.tabs[1].pressed.emit()
	panel.heal()
	check(old.siege.fire==old.arcade_horde.CAMP_MAX,id+" heal leaves a full Arcade hearth full")
	old.siege.fire=50;panel.heal()
	check(old.siege.fire==old.arcade_horde.CAMP_MAX,id+" heal restores the Arcade cap")
	panel.tabs[0].pressed.emit()
	panel.breach.start_button.pressed.emit()
	check(paused and old==fort.session and panel.breach.confirm,id+" reset needs confirmation")
	panel.breach.start_button.pressed.emit()
	await process_frame;await process_frame
	var g:Node3D=fort.session
	g.updating=false
	var lab=g.engineering.breach
	check(lab.phase==1 and not paused and g.arcade_horde.sections==3,id+" starts on a fresh session")
	if lab.phase!=1:
		quit(1)
		return
	var first_slot:Vector2=lab.spot
	g._set_play_focus(true)
	press_f3()
	var t:float=g.now
	await physics_frame;await physics_frame
	check(paused and g.engineering.opened and lab.done==0 and g.now==t,id+" frozen panel shouldn't advance objectives")
	press_f3()
	check(not paused and not g.engineering.opened,id+" F3 resumes rehearsal")
	var money:int=-1
	for i in 2000:
		g.tick(.025,Vector2.ZERO);lab.observe()
		if lab.phase==2 and money<0: money=g.arcade_horde.sections
		if lab.phase not in [1,2]: break
	check(lab.phase==3 and lab.done==2 and money==1,id+" actual scout and breach")
	check(lab.next_action.visible and g.arcade_horde.sections==1,id+" one section rebuild offered")
	for i in 160: g.tick(.025,Vector2.ZERO);lab.observe()
	check(g.siege.phase=="rehearsal" and g.arcade_horde.sections==1,id+" no wave bonus or queued raid")
	var before:int=g.arcade_horde.sections
	lab.next_action.pressed.emit()
	check(lab.phase==4 and lab.done==3 and g.arcade_horde.sections==before-1,id+" rebuilt from stock")
	check(not lab.next_action.visible and not lab.marker.visible,id+" completion exits slot overlay")
	lab.next_action.pressed.emit()
	check(g.arcade_horde.sections==0,id+" cannot pay twice")
	for scenario in ["kill_scout","clear_squad","reverse_wall"]:
		g._set_play_focus(true)
		press_f3()
		check(g.engineering.opened and paused,id+" F3 reopens during rehearsal")
		lab.start_button.pressed.emit()
		await process_frame;await process_frame
		g=fort.session;g.updating=false;lab=g.engineering.breach
		check(lab.spot==first_slot and lab.phase==1 and lab.done==0 and lab.squad.is_empty() and g.arcade_horde.sections==3,id+" fresh repeat, same slot")
		if scenario=="reverse_wall":
			while lab.phase in [1,2] and g.now<60.:
				g.tick(.025,Vector2.ZERO);lab.observe()
			check(lab.phase==3 and g.arcade_horde.sections==1,id+" waiting for reversed wall")
			g.build.choose("wall")
			g.build.rotate_piece()
			g.build.rotate_piece()
			var placed:String=g.arcade_horde.place("wall",lab.spot,g.build.rotation_index)
			lab.observe()
			check(placed!="" and is_equal_approx(float(g.build.records[placed].yaw),PI),id+" actual half turn")
			check(lab.phase==4 and lab.done==3 and g.arcade_horde.sections==0 and g.build.selected=="wall",id+" reversed wall closes gap and keeps preview")
			continue
		# Exercise both ways to empty the artificial queue before a real objective.
		var opening_sections:int=g.arcade_horde.sections
		if scenario=="kill_scout":
			g.siege._damage(lab.scout,int(lab.scout.hp),lab.scout.at)
		else:
			while lab.phase==1 and g.now<10.:
				g.tick(.025,Vector2.ZERO);lab.observe()
			check(lab.phase==2,id+" pack active before manual removal")
			opening_sections=g.arcade_horde.sections
			g.engineering.lab.clear_spawns()
		g.tick(.025,Vector2.ZERO);lab.observe()
		check(lab.phase==-1 and g.siege.wave==1 and g.siege.phase=="rehearsal",id+" no ordinary wave clear")
		check(g.siege.kills==0 and g.arcade_horde.sections==opening_sections and not g.events.any(func(e): return e.kind in ["arcadeBreak","arcadeStage"]),id+" interrupted stage produces no payout")
	fort._leave_live();await process_frame
	check(not paused,id+" exit returned control")
	print("BREACH_PRESET ",id," ok=",bad==0," elapsed=25ms ticks; finances: 20→15→5→0")
	quit(1 if bad else 0)
