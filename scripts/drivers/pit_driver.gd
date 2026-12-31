extends DriverRig
## Skin and suit meshes share the game's vertex-packed material. Each instance
## owns its poses. No writes to the kart, even when it is outside the tree.
@export var model_path: String
@export var energy := 1.0
@export var tempo := 1.0
var hovering := false
var jacket: Node3D
var head: Node3D
var eyes: Node3D
var grin: Node3D
var lip_rest: Transform3D
var soft: Array[Node3D] = []
var age := 0.0
var phase := 0.0
var lean := 0.0
var gaze := 0.0
var thrust := 0.0
var dizzy := 0.0
var jolt := 0.0
var cheer := 0.0
var finish_age := 0.
var hop := 0.0
var squash := 0.0
var gold := 0.0
var waist: Vector3
var load_shift := 0.
var wind := 0.
var ripple := 0.
var drag := 0.
var floating := 0.
var soft_rest: Array[Vector3] = []
var scarf: Array[bool] = []

class Arm:
	var upper: Node3D
	var lower: Node3D
	var palm: Node3D
	var grip: Marker3D
	var side: float
	var shoulder: Vector3
	var grip_frame := Basis.IDENTITY

	func _init(rig: DriverRig, suffix: String, marker: Marker3D, sign_x: float) -> void:
		upper = rig.get_node("Wob_Upper" + suffix)
		lower = rig.get_node("Wob_Lower" + suffix)
		palm = rig.get_node("Wob_Palm" + suffix)
		grip = marker
		shoulder = upper.position
		side = sign_x
		# Wheel-local Z is tangent to the rim. On bars the tangent is X,
		# with the knuckles above the bar and thumbs toward the centre.
		if rig.kart_model.wheel_anchor.basis.is_equal_approx(Basis.IDENTITY):
			grip_frame = Basis(Vector3.UP * side, Vector3.BACK, Vector3.RIGHT * side)

	# Equal-length two-link IK. The outward/downward elbow pole stays on the
	# same side of the wheel. Stretch the knit slightly at maximum reach.
	func solve(seat_inv: Transform3D, torso: Transform3D, lift: float, pump: float) -> void:
		var target := seat_inv * grip.global_transform
		var a := torso * shoulder
		var b := target.origin
		var wrist := target.basis * grip_frame
		var outward := Vector3(side, -.62, 0.)
		if lift > 0.:
			# Sweep around the cheek before curling the glove up. Keep the
			# elbow outside the torso as the wrist rises past the shoulder.
			var raised := a + Vector3(.39, .36 + .115 * pump, -.06)
			b = b.lerp(raised, lift) + Vector3(.09, .035, -.10) * sin(PI * lift)
			wrist = wrist.slerp(Basis.from_euler(Vector3(1.05, -.4, -.3)), lift)
			outward = outward.lerp(Vector3(.62, -.8, .35), lift)
		palm.transform = Transform3D(wrist, b)
		# End the sleeve at the heel of the glove, clear of the rim.
		b += wrist.y * .057
		var delta := b - a
		var pole := outward.slide(delta.normalized()).normalized()
		var reach := .29
		var bend := sqrt(maxf(.004, reach*reach - delta.length_squared()*.25))
		var elbow := (a + b)*.5 + pole*bend
		upper.transform = segment(a, elbow)
		lower.transform = segment(elbow, b)

	func segment(a: Vector3, b: Vector3) -> Transform3D:
		var z := a - b
		var aim := Basis.looking_at(-z.normalized(), Vector3.FORWARD if absf(z.normalized().y) > .999 else Vector3.UP)
		aim.z *= z.length()/.29
		return Transform3D(aim, a)

var arms: Array[Arm] = []

func _install(parent: Node3D, part: Dictionary) -> void:
	var pivot := parent
	if part.kind != "body":
		pivot = Node3D.new()
		pivot.name = part.name
		pivot.transform = part.xf
		parent.add_child(pivot)
		match part.kind:
			"head": head = pivot
			"eye": eyes = pivot
			"wob":
				if part.name == "Wob_Grin":
					grin = pivot
					lip_rest = pivot.transform
				elif part.name == "Wob_Jacket":
					jacket = pivot
				elif not part.name.begins_with("Wob_Upper") and not part.name.begins_with("Wob_Lower") and not part.name.begins_with("Wob_Palm"):
					soft.append(pivot)
					soft_rest.append(pivot.rotation)
					scarf.append("scarf" in String(part.name).to_lower())
	if part.mesh:
		var shape := MeshInstance3D.new()
		shape.mesh = part.mesh
		shape.material_override = KartModel.shared_material()
		if part.kind == "eye":
			shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(shape)
	for child in part.kids:
		_install(pivot, child)

func rig_attached(model: KartModel) -> void:
	var parts := KartModel._racer_template(model_path)
	if parts.is_empty():
		push_error("Missing pit driver " + model_path)
		return
	_install(self, parts)
	# The vintage roadster seat has no booster for its original pilot.
	if model.racer_name == "Remy":
		var rise := maxf(0., model.wheel_anchor.position.y - model.seat_anchor.position.y - .44)
		jacket.position.y += rise
		$Wob_UpperL.position.y += rise
		$Wob_UpperR.position.y += rise
	waist = jacket.position
	phase = posmod(model.racer_name.hash(), 70) * .085
	hovering = model.racer_name == "Boo Neutral"
	if hovering:
		return
	arms.append(Arm.new(self,"L",model.grip_l,-1.0))
	arms.append(Arm.new(self,"R",model.grip_r,1.0))
	_pose_arms()

func _pose_arms(lift := 0., pump := 0.) -> void:
	if not is_inside_tree():
		return
	var inv := global_transform.affine_inverse()
	var pose := jacket.transform.translated_local(-waist)
	for arm in arms:
		arm.solve(inv, pose, lift if arm.side > 0. else 0., pump)

func driver_update(s: DriverState, dt: float) -> void:
	var previous := state
	super(s, dt)
	if not jacket:
		return
	age += dt
	var t := age*tempo
	var follow := 1.0-exp(-11.0*dt)
	var steer := s.steer_input * minf(1.0,s.speed_ratio)
	if s.drift_active:
		steer = s.drift_direction*(.81+.15*s.drift_tier)
	# Lead into the bend before the weight of the shoulders catches up.
	# Inputs are independent of the render rate, including after a pause.
	var pace := clampf(s.speed_ratio,0.,1.24)
	var force := 0.
	if previous and dt > .0001 and dt < .16 and not (s.frozen or previous.frozen or s.spinout_active):
		force = clampf((s.speed-previous.speed)/(dt*19.),-1.,1.)
	load_shift = lerpf(load_shift,force,1.-exp(-dt*7.))
	# Integrate wind over the frame, so the scarf stays on the same beat
	# at 30 and 120 Hz even when the airflow changes abruptly.
	var target := pace*pace
	var decay := 1.-exp(-dt*5.)
	var airflow := target*dt+(wind-target)*decay/5.
	ripple += tempo*(4.2*dt+5.1*airflow)
	wind = lerpf(wind,target,decay)
	floating = lerpf(floating,0. if s.grounded or s.frozen else 1.,1.-exp(-dt*9.))
	var mid_lean := lerpf(lean,steer,1.-exp(-dt*3.7*tempo))
	lean = lerpf(lean,steer,1.-exp(-dt*7.4*tempo))
	drag = lerpf(drag,mid_lean,1.-exp(-dt*4.3))
	# Lead with the eyes, then the shoulders. The kart state stays read-only.
	var turn := clampf(s.steer_input + s.slip_angle*.45,-1.,1.)
	gaze = lerpf(gaze,turn*smoothstep(.08,.63,s.speed_ratio),1.-exp(-dt*15.))
	thrust = lerpf(thrust,(1.35 if s.boost_kind==1 else 1.0) if s.boost_active else 0.,follow)
	dizzy = lerpf(dizzy,1.0 if s.spinout_active else 0.,1.0-exp(-dt*(8. if s.recovering else 14.)))
	if s.spinout_started:
		dizzy = .55
	if s.wall_impact > 0.0:
		jolt = -s.wall_side*minf(1.0,s.wall_impact/9.)
	if s.hopped:
		hop = 1.
	if s.landing_speed > 0.:
		squash = minf(1.,s.landing_speed/4.0)
	if previous:
		if s.drift_tier == 3 and previous.drift_tier != 3:
			gold = 1.
		if s.finished and not previous.finished:
			cheer = 1.
		elif s.place > 0 and s.place < previous.place:
			cheer = maxf(cheer,.38)
	var happy := cheer*(.65+.35*cos(15.*age)) + gold*.46
	var breath := sin(t*2.75+phase)
	# In the showroom, look over to the other grid slots, pause, then
	# settle back. Hold the glance long enough to read on a small screen.
	var beat := fposmod(t + phase, 6.4)
	var peek := smoothstep(1.45, 1.98, beat) * (1. - smoothstep(2.68, 3.38, beat)) if s.frozen else 0.
	var glance := .19 * peek * (1. if phase < 3. else -1.)
	var bank := (lean*.265+jolt*.23+sin(20.*age)*dizzy*.31)*energy
	var pull := .076*load_shift + thrust*.13 + happy*.16 + sin(16.*age)*dizzy*.13
	var spring := floating*.036 + hop*(.042-.075*hop) - squash*.046 + happy*.042
	jacket.position = waist + Vector3(.022*lean,.005*breath+spring*.5,.015*load_shift)
	if hovering:
		jacket.position.y += .043 * sin(3.4*t + phase) + .067 * happy
	jacket.rotation = Vector3(pull+spring*1.5-.067*pace, .18*s.slip_angle-.088*lean,-bank)
	jacket.scale.y = 1.+spring+.009*breath
	# Counter-roll into the turn and keep the eyes level over the landing.
	head.rotation = Vector3(
		.024*breath-.37*pull-.13*gold-.065*floating-.35*s.pitch,
		glance-.14*lean-.39*gaze*(1.-dizzy)+.32*dizzy*sin(18.*age),
		.34*bank-.38*s.roll+.095*cheer*sin(13.*age)-.35*glance)
	# A quick close and a slower release. Stagger the cadence by driver
	# without consuming the race RNG. The boost and smile ease into a squint.
	var cycle := 7.6 + .19*phase
	var clock := fposmod(t+phase*.23, cycle)
	var blink := clock - (2.8 if clock < 4.5 else 5.9+.21*phase)
	var open := smoothstep(.012, .072 if blink < 0. else .126, absf(blink))
	var squint := clampf(.12*thrust+.17*happy+.15*squash+.26*dizzy, 0., .4)
	eyes.scale.y = lerpf(.09, 1.-squint, open)
	for i in soft.size():
		# Trailing cloth streams back. Small tufts ripple in sequence with
		# much less deflection, preserving their attachment to the head.
		var wave := ripple+phase-i*.69
		var flutter := (.67*sin(wave)+.33*sin(1.73*wave+phase))*(.026+.069*wind)
		var lag := lean-drag
		var bend := Vector3(flutter-.14*thrust+spring*2.1,lag*.24,-drag*.16+flutter*.72)
		if scarf[i]:
			bend.x += flutter-.24*wind-.14*floating
			bend.y -= drag*.42
		else:
			bend *= .53
		soft[i].rotation = soft_rest[i]+bend
	# Only release a grip after the car has crossed the line. The left
	# glove stays locked to the steering wheel throughout the celebration.
	finish_age = finish_age + dt if s.finished and s.is_player else 0.
	var lift := smoothstep(.83, 1.32, finish_age) * (1. - smoothstep(2.36, 2.88, finish_age))
	var pump := .5 + .5 * cos((finish_age - 1.38) * 7.3)
	if s.place > 3:
		pump *= .38
	if grin:
		# Follow the sloping muzzle as the jaw closes. A short, soft smile
		# opens wider on a pass, boost or the winning wave.
		var delight := clampf(maxf(lift, happy + thrust*.76 + (.36 if s.frozen else 0.)), 0., 1.)
		var close := .13 * (1.-delight)
		var shape := Basis.IDENTITY
		shape.y = Vector3(0., 1.-close, close*1.19)
		grin.transform = lip_rest * Transform3D(shape, Vector3(0.,0.,-.011*close))
		head.rotation.z += .069*(1.-absf(lean)*.5) + breath*.014
		head.rotation.x += .095 + .069*delight
		eyes.scale.y *= 1. - .108*delight
	if lift > 0.:
		jacket.rotation.z += lift * .055
		jacket.position.y += lift * pump * .025
		head.rotation.z -= lift * .10
		head.rotation.x += lift * .06 * pump
		eyes.scale.y = lerpf(eyes.scale.y, 1., lift)
	if s.finished:
		head.rotation.y = lerpf(head.rotation.y, kart_model.grid_gaze.y, smoothstep(.9, 1.22, finish_age))
	if not hovering:
		_pose_arms(lift, pump)
	hop = move_toward(hop,0.,dt*3.9)
	squash *= exp(-dt*11.)
	jolt *= exp(-dt*8.)
	gold = move_toward(gold,0.,dt*3.5)
	cheer = move_toward(cheer,0.,dt*.71)
