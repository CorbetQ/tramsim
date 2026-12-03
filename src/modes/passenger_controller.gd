class_name PassengerController
extends RefCounted
const EYE := 1.65
const WALK_SPEED := 1.4
const MAX_STEP_M := 0.45
var position := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var train_id := ""
var ride_distance := 4.0
var lateral := 0.0
var seated := false
## Radians per logical pixel. Kept separate from movement speed and frame rate.
var look_sensitivity := 0.003

func look(delta: Vector2) -> void:
	var sensitivity := clampf(look_sensitivity, 0.0005, 0.01)
	yaw=wrapf(yaw-delta.x*sensitivity,-PI,PI);pitch=clampf(pitch-delta.y*sensitivity,-1.2,1.2)

func walk(input: Vector2, dt: float, ground: Callable, clear: Callable) -> void:
	var direction := Vector3(input.x,0,input.y).limit_length()*WALK_SPEED*dt
	direction=direction.rotated(Vector3.UP,yaw)
	var count := maxi(1,ceili(direction.length()/.2))
	for i in count:
		var candidate := position+direction/count
		var y: float = ground.call(candidate)+EYE
		if absf(y-position.y)>MAX_STEP_M:continue
		candidate.y=y
		if clear.is_valid() and not clear.call(position,candidate):continue
		position=candidate

static func can_board(speed: float, door_open: float, distance: float, height_difference: float) -> bool:
	return absf(speed)<.1 and door_open>.9 and distance<=2.7 and absf(height_difference)<1.2
