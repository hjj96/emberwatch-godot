@tool
extends RefCounted
## Preserve the tell, weapon and elemental colour. Cut repeating trim
## first, so that a boss can still be recognised in a crowd.
const Carving = preload("res://scenes/bestiary/style/carving.gd")
const Cloth = preload("res://scenes/bestiary/style/outfit.gd")

static func apply(id: String, cut: Carving) -> void:
	for part in cut.pieces:
		if part.cut: continue
		var joint := String(part.joint)
		var p := part.center()
		var size := part.box.size
		match id:
			"B01-gorr":
				if joint=="Body":
					if p.y>5.05 and absf(p.z)>.4 and size.z<.68: part.cut = true # one spike per shoulder
					elif p.y>5.25 and size.z<.68 and absf(p.x)>1.5:
						cut.trim(part,Vector3(.84,.72,.84),Vector3(p.x,4.93,0.))
					if size.x>4.7 and size.y>2.: cut.tint(part,Color("98a955"))
				if joint.begins_with("Foot") and size.x<.34: part.cut = true
				if joint=="GripL" and size.x<.5 and p.y>5.6: part.cut = true
			"B02-matriarch":
				if joint=="Abdomen" and size.x>5.: cut.tint(part,Color("53293f"))
				if joint.begins_with("Tibia") and size.x<1.: cut.tint(part,Cloth.BRASS,.38)
				if joint=="Heart": cut.tint(part,Color("e3355e"),.227)
			"B03-lich":
				if joint.begins_with("BoneGuard") and p.y>4.9 and absf(p.x)>2.112:
					part.cut = true
				if joint=="Crown" and p.y>6.35 and size.y<.96: part.cut = true
				if joint=="Body" and size.y>3.: cut.tint(part,Color("272334"))
			"B04-crab":
				if joint=="Bastion" and size.z>4. and size.x<1.:
					cut.tint(part,Cloth.IRON,.5)
				if joint.begins_with("Knee") and size.x<.72: part.cut = true
				if joint.begins_with("Forearm"): cut.tint(part,Cloth.IRON,.4)
			"B05-elder":
				if joint.begins_with("LogFist") and size.x>2.42: cut.tint(part,Color("627842"))
				if (joint.begins_with("Branch") or joint=="Crown") and size.y<.653:
					cut.tint(part,Color("d77732"))
			"B06-eclipse":
				if joint=="Skirt" and size.y>1. and p.y<1.16: cut.tint(part,Color("9d5343"),.51)
				if joint=="Body" and size.x>4.: cut.tint(part,Color("46203e"))
			"B07-kraken":
				# Let the taper of each arm read at the end of the curl.
				if joint.begins_with("Tentacle") or joint.begins_with("Curl"):
					if size.x<.313 and size.y<.36: part.cut = true
					elif size.x<.623: cut.tint(part,Color("a7c7ae"))
				if joint=="Maw" and size.y>3.7: cut.tint(part,Color("1c6465"))
			"B08-minotaur":
				if joint.begins_with("Plate") and size.x>2.: cut.tint(part,Cloth.BRASS,.562)
				if joint=="Stampede" and size.x>4. and size.y>3.:
					cut.fit(part,Vector3(.948,1.,1.))
			"B09-glacier":
				# Leave the raised body and the four independent supports intact.
				if joint.begins_with("Pillar") and size.x<.44: part.cut = true
				if joint=="Avalanche" and p.y>4.4:
					if size.x>2.: cut.tint(part,Color("64bace"),.22)
					else: cut.tint(part,Color("377eab") if p.z<2. else Color("3c6998"),.14)
			"B10-dragon":
				if joint=="Drake" and size.y<1. and p.z<-1.:
					cut.tint(part,Color("ff9939") if p.y>3.7 else Color("d96530"),.193)
				if joint.begins_with("Wing") and size.x>4. and size.z<.47:
					cut.tint(part,Color("ef7d2c"))
