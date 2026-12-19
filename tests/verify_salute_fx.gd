extends SceneTree
# Saturation and cost over a whole volley with 1–3 valid targets. Works even
# headless: production game intentionally skips constructing render nodes there.
const FX = preload("res://scenes/valhalla_salute_fx.gd")
var bad := 0
func _initialize() -> void: call_deferred("_exercise")
func check(truth:bool,msg:String) -> void:
	if not truth:
		bad+=1
		push_error(msg)

func _exercise() -> void:
	var fx:=FX.new()
	root.add_child(fx)
	fx.setup()
	var peak:=0
	var glows:=0
	var all_spots:=[Vector3(0,0,-4),Vector3(0,0,-6.8),Vector3(0,0,-9.6)]
	var sample_phases:=[.48,.78,.85,1.04,1.08,1.43,1.77,2.1]
	var phases_seen:={}
	for count in range(1,4):
		var spots:=all_spots.slice(0,count)
		fx.stage(Vector3(0,1.6,0),spots,Vector2.UP)
		for frame in range(601):
			var t:=frame/250.0
			fx.pose(t)
			peak=maxi(peak,fx.used)
			glows=maxi(glows,fx.lamps)
			if count==3:
				for phase:float in sample_phases:
					if absf(phase-t)<.0021 and fx.used>0: phases_seen[phase]=true
		check(not fx.overflow,"Batch overflow with %d active targets"%count)
		check(fx.used==0 and fx.lamps==0,"Stale tail after last frame")
		check(fx.get_child_count()==2 and fx.mm.instance_count==128,"Render nodes or primary pool size changed")
	check(phases_seen.size()==sample_phases.size(),"Missing visual at a key beat")
	print("SALUTE FX: tested 1803 time samples (1/2/3 targets), nonempty key phases=",phases_seen.size()," peak solid=",peak,"/128, local glows=",glows,"/8, render batches=",fx.get_child_count()," failures=",bad)
	quit(0 if bad==0 else 1)
