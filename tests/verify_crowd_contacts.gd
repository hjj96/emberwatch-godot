extends "res://tests/verify_mob_combat.gd"
## Compare the production contact solver to the portable one on the same
## snapshot. No actors are advanced between runs, including the hero.
const CONTACTS = preload("res://scenes/body_contacts.gd")

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	g.progress.coins=100
	_check(g.arcade_horde.place("wall",Vector2(4,4),.52)!="","rotated wall")
	g.battle_forge.grant_card(1)
	_check(g.battle_forge.place_card(1,Vector2(-4,4))!="","tower")
	_check(raid.begin(),"wave")
	var obstacle: Dictionary={}
	for row: Dictionary in g.resources.values():
		if row.type=="tree" and row.hp>0:
			obstacle=row
			break
	_check(not obstacle.is_empty(),"live tree")
	var tree:=Vector2(obstacle.x,obstacle.z)
	var positions: Array[Vector2]=[Vector2(4,4),Vector2(-4,4),tree,tree]
	var worst:=0.0
	var used:=false
	for stage in positions.size():
		if stage==3: obstacle.hp=0
		var solver:=CONTACTS.new()
		solver.limit=g.data.meta.limit
		var center:=positions[stage]
		solver.add_body(center+Vector2(.5,.2),.46,.0,solver.HOST)
		for i in 300:
			var p:=center+Vector2(i%20-10,i/20-7)*.81+Vector2.from_angle(i*2.39)*.07
			var radius:=.29+.045*(i%9)
			solver.add_body(p,radius+.045,2.5 if i%19==0 else .0,0,{"stats":{"radius":radius}})
		solver._resolve(g,false)
		var reference:=PackedVector2Array()
		var moved:=0
		for body in solver.bodies:
			reference.append(body.at)
			if body.at!=body.start: moved+=1
			body.at=body.start
		_check(moved>180,"fixture must exercise dense contacts")
		if raid.horde_kernel and raid.horde_kernel.has_method("solve_contacts"):
			used=solver._native(g)
			_check(used,"native solver unavailable")
		else:
			solver._resolve(g,false)
		for i in reference.size():
			worst=maxf(worst,reference[i].distance_to(solver.bodies[i].at))
	_check(worst<.0001,"contact separation drift %f"%worst)
	print("CROWD CONTACTS 4 x 301 native=",used," max_delta=",worst," errors=",errors.size())
	fort._leave_live()
	fort.queue_free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
