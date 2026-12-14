extends RefCounted
## Independent closed racing lines. Each knot holds X, Z, height and road half-width.
static func course(i: int) -> Dictionary:
	var theme := Themes.get_theme(i%4)
	var d := {"theme": theme,"seed": 290 + i*23, "island_center": Vector2(0,0),
		"island_radius": 380.0,"lagoon_center":Vector2(313,94),"lagoon_radius":51.0,
		"hill_center":Vector2(-100,-184),"lighthouse":Vector2(-293,-306)}
	var knots: Array
	match i:
		4:
			d.name = "Petalwind Downs"
			d.item_rows = [.109,.327,.55,.795]
			d.boost_pads = [[.06,3],[.206,-3],[.365,3],[.545,-3],[.645,3],[.864,-3]]
			theme.merge({"sky_top":Color("227cc2"),"sky_mid":Color("6dc5fa"),"clouds":.35,"sun_energy":1.58,
				"sun_color":Color("fff2d2"),"sun_rot":Vector3(-44,-24,0),"g1":Color("549c47"),
				"g2":Color("a3c353"),"barrier_a":Color("fff6db"),"barrier_b":Color("ea6780"),
				"road":Color("685d67"),"road_cracks":.21},true)
			# The short sprint. A crest hides the valley until the second turn.
			knots = [[0,0,5,10],[0,-82,7,10],[0,-150,11,9.5],[-38,-199,16,9],
				[-112,-192,20,9],[-193,-136,25,9],[-219,-65,27,9],[-179,-19,24,9],
				[-111,-18,21,9],[-84,28,16,9],[-132,87,13,9],[-136,161,10,9],
				[-67,209,8,10],[34,218,6,10],[126,181,5,10],[178,110,5,9.5],
				[183,18,7,9],[156,-52,9,9],[103,-65,10,9],[76,-21,10,9],
				[87,44,8,9],[61,92,5,9],[15,82,5,9.5]]
		5:
			d.name = "Emberkeep"
			d.item_rows = [.127,.347,.592,.83]
			d.boost_pads = [[.04,-3],[.196,3],[.31,-3],[.427,3],[.637,-3],[.774,3],[.92,-3]]
			theme.merge({"sky_top":Color("341d4a"),"sky_mid":Color("77304a"),"sky_horizon":Color("ff9a52"),
				"sun_rot":Vector3(-24,-48,0),"sun_color":Color("ffad78"),"sun_energy":1.42,
				"fog":Color("a9574f"),"fog_density":.002,"ambient":.65,"clouds":.29,
				"rock":Color("382b47"),"rock_c":Color("623644"),"g1":Color("633b43"),"g2":Color("442b38"),
				"barrier_a":Color("c4512c"),"barrier_b":Color("38283e"),"road":Color("443347"),
				"line":Color("ffb04a"),"glow":.34},true)
			# Siege gate, switchback climb, ridge sweeper, then a hard right at the keep.
			knots = [[0,0,8,10],[0,-80,10,10],[0,-145,13,9.5],[37,-189,15,9],[110,-179,18,9],
				[167,-126,22,9],[162,-65,25,9],[98,-26,28,9],[73,31,30,9],[115,79,33,9],
				[190,70,36,9.5],[249,9,40,10],[277,-101,43,10],[244,-205,43,10],
				[159,-260,39,10],[40,-281,35,10],[-80,-253,32,10],[-145,-190,30,9],
				[-121,-123,26,9],[-80,-68,22,9],[-105,-18,18,9],[-192,-4,15,9],
				[-236,42,11,9.5],[-217,126,9,10],[-143,185,7,10],[-52,185,6,10],[-4,133,7,10],[0,65,8,10]]
		6:
			d.name = "Aurora Station"
			d.item_rows = [.114,.364,.563,.816]
			d.boost_pads = [[.05,3],[.24,3],[.387,-3],[.53,-3],[.671,3],[.763,-3],[.91,-3]]
			theme.merge({"sky_top":Color("071943"),"sky_mid":Color("114d76"),"sky_horizon":Color("42d6b7"),
				"fog":Color("41799a"),"fog_density":.002,"stars":1.,"clouds":.19,
				"sun_color":Color("b8dbff"),"sun_rot":Vector3(-37,-22,0),"sun_energy":1.12,
				"ambient":.55,"barrier_a":Color("7254b6"),"barrier_b":Color("3fbacd"),
				"road":Color("394a70"),"line":Color("6efde2"),"glow":.6},true)
			d.lagoon_center = Vector2(-152,54)
			d.lagoon_radius = 94.
			# A frozen lake hairpin leads into three fast observatory bends.
			knots = [[0,0,6,10],[0,-88,6,10],[-6,-170,8,10],[-54,-234,10,9.5],
				[-129,-251,12,9],[-172,-205,14,9],[-147,-151,13,9],[-93,-115,10,9],
				[-107,-63,7,9],[-191,-44,5,9.5],[-257,17,4,10],[-250,116,4,10],
				[-196,199,6,10],[-91,256,8,10],[10,253,12,9.5],[82,195,17,9],
				[138,117,22,9],[211,107,26,9],[268,61,31,9.5],[265,-41,35,10],
				[209,-145,33,10],[156,-184,29,9],[101,-161,23,9],[102,-73,17,9],
				[133,10,13,9],[94,65,10,9],[28,75,7,10]]
		7:
			d.name = "Prism Overdrive"
			d.item_rows = [.13,.312,.532,.764]
			d.boost_pads = [[.038,3.5],[.076,-3.5],[.176,-3],[.272,3],[.399,3],[.438,-3],[.61,3],[.71,-3],[.87,-3],[.934,3]]
			theme.merge({"sky_top":Color("120934"),"sky_mid":Color("2e155f"),"sky_horizon":Color("bb488f"),
				"sun_color":Color("afbcff"),"fog":Color("422160"),"fog_density":.0025,"sun_energy":1.23,
				"ambient":.79,"road":Color("292644"),"line":Color("56fdfa"),"glow":1.15,
				"barrier_a":Color("18a5bd"),"barrier_b":Color("ce3481")},true)
			# A long acceleration straight and two linked loops close the cup.
			knots = [[0,0,4,11],[0,-103,7,11],[0,-182,13,10.5],[30,-244,19,10],
				[108,-270,23,10],[207,-233,25,10],[273,-147,27,10],[265,-39,25,10],
				[226,34,22,9.5],[166,33,18,9.5],[153,-43,14,9],[167,-116,11,9],
				[128,-153,10,9],[78,-133,9,9],[67,-68,7,9],[75,18,6,9.5],
				[73,99,6,10],[24,190,9,10],[-76,251,12,10],[-179,238,16,10],
				[-250,177,19,10],[-267,74,20,10],[-205,0,19,10],[-155,-86,15,9.5],
				[-100,-105,11,9],[-67,-54,8,9],[-106,15,6,9],[-127,80,5,9],
				[-89,128,4,10],[-27,114,4,10],[0,62,4,11]]
	d.control = []
	for k in knots:
		d.control.append(Vector4(k[0],k[1],k[2],k[3]))
	return d
