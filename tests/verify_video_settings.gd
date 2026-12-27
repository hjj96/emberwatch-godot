extends SceneTree
## New display controls on the real Window, plus a simulated timeout and
## shared input during a paused game. Never write to a player's preferences.
const VIDEO = preload("res://scenes/video_options.gd")
const LANG = preload("res://scenes/language.gd")
var profile := "user://display-test-%d.cfg"%OS.get_process_id()
var errors := 0
var menu: Control
var graphical := DisplayServer.get_name()!="headless"
var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		errors+=1
		push_error("DISPLAY "+label)

func press(key: String) -> void:
	var b:=menu.find_child(key,true,false) as Button
	check(b!=null and b.is_visible_in_tree() and not b.disabled,"available "+key)
	if b.toggle_mode: b.button_pressed=true
	b.pressed.emit()

func frame(label: String) -> void:
	await process_frame
	await process_frame
	if graphical and not dir.is_empty():
		await RenderingServer.frame_post_draw
		var shot:=root.get_texture().get_image()
		check(shot.save_png(dir.path_join(label+".png"))==OK,label)

func invalid_profile() -> void:
	var bad:=ConfigFile.new()
	bad.set_value("graphics","scaling_3d_scale",0.0)
	bad.set_value("graphics","brightness","very low")
	bad.set_value("graphics","textures",99)
	bad.set_value("graphics","shadows",-2)
	bad.set_value("input","sensitivity",-50)
	bad.set_value("input","invert_y",1)
	bad.set_value("display","max_fps",5)
	VIDEO.load_config(bad,root)
	check(VIDEO.quality()==2 and VIDEO.brightness==100 and VIDEO.sensitivity==100 and
			not VIDEO.invert_y and Engine.max_fps==0,"invalid saved settings should fall back to defaults")

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	menu=fort.menu._settings
	menu.graphics_path=profile
	invalid_profile()
	LANG.select("ru")
	await frame("title")
	fort.menu._open_settings()
	for i in 4:
		press("Page%d"%i)
		await frame("page%d"%i)
		var bounds:Rect2=menu.get_node("Graphics").get_global_rect()
		for child in menu.find_children("*","Control",true,false):
			if child.is_visible_in_tree() and child is BaseButton:
				check(bounds.grow(1).encloses(child.get_global_rect()),str(child.name)+" overflows")
	press("Page0")
	menu._controls.Brightness.value=120
	check(fort.viewport_lighting.environment.adjustment_enabled and is_equal_approx(fort.viewport_lighting.environment.adjustment_brightness,1.2),"brightness")
	press("VSync0")
	menu._fps.item_selected.emit(2)
	check(Engine.max_fps==60 and not VIDEO.vsync,"fps limit and sync")
	var prior: bool=VIDEO.fullscreen
	var initial:=root.size
	press("WindowMode%d"%int(not prior))
	await frame("confirm")
	check(not menu._video_test.is_empty() and VIDEO.fullscreen!=prior,"mode preview")
	menu._deadline=0
	menu._process(.1)
	check(menu._video_test.is_empty() and VIDEO.fullscreen==prior,"rollback")
	await process_frame
	if graphical: check(root.size==initial,"restore original pixels")
	if VIDEO.fullscreen:
		press("WindowMode0")
		press("KeepDisplay")
	if menu._values.size()>1:
		menu._resolution.item_selected.emit(1)
		press("KeepDisplay")
		await process_frame
		await process_frame
		if graphical: check(root.size==Vector2i(960,540),"actual window size "+str(root.size))
		check(VIDEO.resolution==Vector2i(960,540),"chosen resolution")
		menu._resolution.item_selected.emit(0)
		menu.close()
		check(VIDEO.resolution==Vector2i(960,540) and menu.visible,"Esc rolls back without dismissing settings")
		var saved:=ConfigFile.new()
		check(saved.load(profile)==OK and saved.get_value("display","resolution")==Vector2i(960,540),"stored only confirmed resolution")
	press("Page1")
	press("Quality0")
	check(not fort.sun.shadow_enabled and root.msaa_3d==Viewport.MSAA_DISABLED,"low preset")
	check(root.texture_mipmap_bias>1.0 and int(root.anisotropic_filtering_level)==0,"texture sampling")
	press("Quality3")
	check(VIDEO.quality()==3 and root.msaa_3d==Viewport.MSAA_4X and is_equal_approx(root.scaling_3d_scale,1.25),"ultra preset")
	press("Quality2")
	press("Textures1")
	check(fort.sun.shadow_enabled and root.texture_mipmap_bias==.5 and VIDEO.quality()==-1,"custom preset")
	press("Page0")
	press("Page1")
	check(menu._hint.text.begins_with("Свои настройки"),"custom settings label after switching tabs")
	press("Page2")
	menu._controls.Sensitivity.value=160
	press("InvertY1")
	press("Language_ru")
	press("Back")
	menu.load_preferences()
	check(VIDEO.sensitivity==160 and VIDEO.invert_y and VIDEO.brightness==120 and VIDEO.max_fps==60 and VIDEO.textures==1,"persistence")
	fort._open_live()
	var g:Node3D=fort.session
	g._set_play_focus(true)
	g.set_physics_process(false)
	var pose:=Vector2(g.yaw,g.pitch)
	if graphical:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		var move:=InputEventMouseMotion.new()
		move.relative=Vector2(10,10)
		g._unhandled_input(move)
		check(is_equal_approx(g.yaw,pose.x-.048) and is_equal_approx(g.pitch,pose.y-.0448),"live sensitivity / inversion")
	g.yaw=pose.x
	g.pitch=pose.y
	g._update_view(.025,true)
	await frame("frontier")
	g.pause_menu.open_menu()
	await frame("pause")
	g.pause_menu._open_settings()
	menu=g.pause_menu.settings
	menu.graphics_path=profile
	press("Page2")
	check(menu._controls.Sensitivity.value==160 and menu._groups.InvertY[1].button_pressed,"pause reads title")
	press("ResetPage")
	check(VIDEO.sensitivity==100 and not VIDEO.invert_y and VIDEO.brightness==120,"reset only one page")
	press("Page1")
	press("ResetPage")
	check(VIDEO.quality()==2 and paused,"restore graphics")
	press("Page0")
	menu._controls.Brightness.value=95
	press("Back")
	var persisted:=ConfigFile.new()
	check(persisted.load(profile)==OK and persisted.get_value("graphics","brightness")==95,"flush slider on Back")
	g.pause_menu.close_menu()
	fort._leave_live()
	fort.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(profile))
	print("DISPLAY graphics, input, rollback, presets, persistence, live pause errors=",errors)
	quit(int(errors>0))
