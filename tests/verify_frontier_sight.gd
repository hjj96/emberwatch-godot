extends SceneTree
## Godot 4.8 --headless --path . --script res://tests/verify_frontier_sight.gd
const IMPRINT = preload("res://scenes/foundation_imprint.gd")
const SIGHT = preload("res://scenes/hero/occlusion.gd")
const RIM = preload("res://scenes/frontier_rim.gd")
var failed:=false

class Foundations extends Node3D:
	var records:={}
	var sequence:=1

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, reason: String) -> void:
	if condition: return
	failed=true
	push_error(reason)

func _contact(imprint: IMPRINT, p: Vector2) -> float:
	var tex:=Vector2i(p/IMPRINT.PITCH+Vector2.ONE*(IMPRINT.SIZE*.5))
	return imprint.field.get_pixelv(tex).r

func _hero_outline() -> void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var camera:=Camera3D.new()
	stage.add_child(camera)
	var hero:=Node3D.new()
	stage.add_child(hero)
	hero.position=Vector3(0.,-SIGHT.MAIN.HERO_TORSO,-8.)
	var body:=MeshInstance3D.new()
	body.name="Body"
	body.mesh=BoxMesh.new()
	hero.add_child(body)
	var sight:=SIGHT.new()
	stage.add_child(sight)
	sight.setup(hero)
	var bat:=Node3D.new()
	stage.add_child(bat)
	var foe:={"family":"flyer","node":bat,"hp":1,"body_radius":.2}
	for projection in [Camera3D.PROJECTION_ORTHOGONAL,Camera3D.PROJECTION_PERSPECTIVE]:
		camera.projection=projection
		sight.sample(camera,[],true)
		check(sight.visible and sight._mask.render_target_update_mode==SubViewport.UPDATE_ONCE,"Missing rim in open view")
		body.position.x+=.1
		sight.sample(camera,[],true)
		check(sight._copies[0].global_transform==body.global_transform,"Outline missed animation")
		body.hide()
		sight.sample(camera,[],true)
		check(not sight._copies[0].visible,"Hidden mesh cast a silhouette")
		body.show()
		# The bat pivots at its centre. Only its lower half overlaps.
		bat.position=Vector3(0.,1.65,-7.)
		sight.sample(camera,[foe],true)
		check(sight.visible and sight._edge.get_shader_parameter("count")==1,"Flying enemy below pivot missed")
		bat.position.y=3.
		sight.sample(camera,[foe],true)
		check(sight.visible and sight._edge.get_shader_parameter("count")==0,"Rim lost or still emphasized above hero")
		sight.sample(camera,[],false)
		check(not sight.visible,"Dead hero kept outline")
		hero.hide()
		sight.sample(camera,[],true)
		check(not sight.visible,"Hidden hero kept outline")
		hero.show()
	stage.free()

func _run() -> void:
	_hero_outline()
	var spark:=RIM.new()
	check(not spark.advance(3.,0.),"A visible permanent boundary")
	check(spark.advance(.2,1.),"No sparks after crossing into the warning zone")
	check(spark.advance(.2,1.+RIM.DURATION*.5),"Missing spark after a brief pause")
	check(not spark.advance(.2,2.) and not spark.advance(1.3,4.) and not spark.advance(.2,7.),"Spark kept playing at the rim")
	check(not spark.advance(2.,8.) and spark.advance(0.,9.),"Failed to rearm after leaving the rim")
	spark.free()
	var cast:=preload("res://assets/frontier-live-heroes.glb").instantiate()
	for seat in ["Hero_host","Hero_guest"]:
		var visible_parts:=0
		var boots:=0
		for part in cast.find_child(seat,true,false).find_children("*","MeshInstance3D",true,false):
			if not SIGHT.in_mask(part.name): continue
			visible_parts+=1
			if part.name.begins_with("FootMesh"): boots+=1
		check(visible_parts>=19 and boots==2,seat+" missing silhouette pieces")
	cast.free()
	var focus:=Vector3(0,0,-8)
	for ortho in [true,false]:
		check(SIGHT.crosses(Vector3(0,-.72,-7),Vector3.UP*1.6,.45,focus,ortho),"Foreground enemy was missed")
		check(not SIGHT.crosses(Vector3(0,-.72,-10),Vector3.UP*1.6,.45,focus,ortho),"Enemy behind hero triggered outline")
		check(not SIGHT.crosses(Vector3(3,-.72,-6),Vector3.UP*1.6,.45,focus,ortho),"Lateral enemy triggered outline")
	var field:=IMPRINT.new()
	var build:=Foundations.new()
	build.records["build-1"]={"type":"turret","x":0.,"z":0.,"yaw":0.}
	build.sequence=2
	field.refresh(build)
	var core:=_contact(field,Vector2.ZERO)
	var penumbra:=_contact(field,Vector2(1.,0))
	check(core>.97 and penumbra>.2 and penumbra<.95 and _contact(field,Vector2(2.,0))==0.,"Tower contact falloff")
	build.records["build-2"]={"type":"wall","x":1.5,"z":0.,"yaw":PI*.5}
	build.sequence+=1
	field.refresh(build)
	check(_contact(field,Vector2(1.5,.9))>.9,"Rotated wall imprint")
	build.records.erase("build-1")
	field.refresh(build)
	check(_contact(field,Vector2.ZERO)==0. and _contact(field,Vector2(1.5,.9))>.9 and _contact(field,Vector2(1.1,0.))>.8,"Stale footprint or missing neighbour")
	build.records.clear()
	build.records["build-3"]={"type":"turret","x":1.5,"z":0.,"yaw":0.,"mount":"deck"}
	build.sequence+=1
	field.refresh(build)
	check(_contact(field,Vector2(1.5,0.))==0.,"Tower on a deck stamped the earth")
	build.free()
	print("FRONTIER SIGHT ok=",not failed)
	quit(int(failed))
