extends SceneTree
# godot --headless --path . --script res://tests/verify_axe_trail.gd
const FX := preload("res://scenes/melee_impact_fx.gd")
const ARC := preload("res://scenes/axe_trail.gd")
const MODE := preload("res://scenes/main_mode.gd")
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	errors+=1
	printerr(message)

func combo(g: Node3D, dt: float, heading: float) -> void:
	var fx: Node3D=g.melee_fx
	var m: RefCounted=g.hero_motion
	var arc: RefCounted=fx.axe
	g.yaw=heading
	for style in [&"side",&"rising",&"overhead"]:
		check(g.attack("") and m.strike_style==style,"Missing swing")
		var until: float=m.strike_end
		var due: float=m.strike_contact
		var saw:=false
		while g.now<until:
			# Include the exact contact frame as well as coarse/intermediate frames.
			var step:=minf(dt,due-g.now) if g.now<due else dt
			g.tick(step,Vector2.ZERO)
			g._update_view(step)
			var points: PackedVector3Array=arc.points.duplicate()
			if points.size()<2: continue
			check(fx.geometry.get_surface_count()==1 and points.size()<=ARC.MAX_POINTS,"Trail mesh budget")
			var real: Vector3=arc.blade.to_global(ARC.EDGE)
			if g.now<=due+.05:
				check(points[-1].distance_to(real)<.01,"Stroke detached from blade")
			if g.now==due:
				# Compare the authored swing and its start in the same model units.
				var at: Vector3=(real-g.actor.global_position).rotated(Vector3.UP,-heading)/MODE.ACTOR_SCALE
				check(absf(at.x)<.06 and at.z< -1.5 and at.z> -1.8,"Blade missed centre at impact "+str(at))
				var start: Vector3=g.actor.to_local(points[0])
				if style==&"side": check(start.x>1.3 and absf(start.y-at.y)<.5,"Side arc")
				if style==&"rising": check(start.y<at.y-.7,"Rising arc")
				if style==&"overhead": check(start.y>at.y+.8,"Overhead arc")
				check(points.size()>=7,"Insufficient blade substeps")
				fx.draw_tick(g.now,g.actor.position,m,g.cam)
				check(points==arc.points,"Repeated view added stroke samples")
				saw=true
		check(saw and arc.points.is_empty(),"Missing contact or hanging arc")

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g: Node3D=fort.session
	g.updating=false
	g.arcade_horde.due=INF
	g.position_xz=Vector2(3.75,-5.7)
	if not g.melee_fx:
		g.melee_fx=FX.new()
		g.add_child(g.melee_fx)
		g.melee_fx.setup(g.actor)
	var fx: Node3D=g.melee_fx
	var tool: Node3D=fx.axe.blade
	check(fx.axe.hand.to_local(tool.global_position).length()<.11,"Axe floats outside the fist")
	combo(g,1./24.,0.)
	combo(g,1./60.,-PI*.5)
	combo(g,1./120.,PI*.67)
	g.rune_hammer.made=true
	check(g.rune_hammer.choose(true) and not tool.visible and g.rune_hammer.carried.visible,"Hammer visibility")
	check(g.attack(""),"Hammer swing")
	while g.now<g.attack_at:
		g.tick(.025,Vector2.ZERO)
		g._update_view(.025)
		check(fx.axe.points.is_empty(),"Axe trace during hammer attack")
	g.siege.phase="prep"
	g.field_stones.carried=1
	for hammer in [true,false]:
		check(g.rune_hammer.choose(hammer),"Weapon swap")
		check(g.field_stones.begin(g.position_xz+Vector2.UP*4.),"Stone declined")
		g._update_view(.01)
		check(g.field_stones.prop.visible and not tool.visible and not g.rune_hammer.carried.visible,"Tool through stone")
		g.field_stones.windup.clear()
		g._update_view(.01)
		check(tool.visible!=hammer and g.rune_hammer.carried.visible==hammer,"Wrong tool on cancel")
	# Moving the hero must not tow old samples around the arena.
	check(g.attack(""),"Moving strike")
	for i in 12:
		g.tick(.01,Vector2.RIGHT)
		g._update_view(.01)
	var points: PackedVector3Array=fx.axe.points.duplicate()
	g.tick(.02,Vector2.RIGHT)
	g._update_view(.02)
	check(points.size()>1 and fx.axe.points.size()>points.size() and points[0]==fx.axe.points[0],"World trail moved with hero")
	g.hero_motion.cancel_strike()
	g._update_view(.01)
	check(fx.axe.points.is_empty(),"Cancelled strike left an orphan ribbon")
	print("Frontier axe arcs 24/60/120 Hz, errors=",errors)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)
