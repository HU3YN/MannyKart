class_name DriverRig
extends Node3D
## Base class for an animated driver that sits in a kart.
##
## Put a scene whose root script extends DriverRig at
##   res://assets/drivers/<driver key>/driver.tscn
## where <driver key> is KartModel.driver_key(name): the racer's name from
## Game.CHARACTERS in lower case with spaces as underscores ("Juke" -> juke).
## KartModel.build() then instances it under KartModel.seat_anchor and, if
## replaces_builtin_driver is on, hides the built-in driver (KartModel.driver).
## No scene there means nothing changes: the built-in driver is used.
##
## The rig's origin is the seat contact point (where the driver's bottom
## sits), -Z forward, +Y up, metres. Every rendered frame the rig gets a
## read-only DriverState in driver_update(). Rigs only animate themselves:
## they must not write to the Kart, the KartModel or anything outside the rig.

## Hide the kart's built-in driver while this rig is shown.
@export var replaces_builtin_driver := true

## The kart model this rig sits in (set before _ready runs).
var kart_model: KartModel
## The latest state handed to driver_update.
var state: DriverState


## Called once by KartModel right after the rig is added under the seat anchor.
## Steering-wheel grips are KartModel.grip_l / KartModel.grip_r (Marker3D, they
## turn with the wheel); the wheel pivot is KartModel.wheel_anchor.
func rig_attached(_model: KartModel) -> void:
	pass


## Called every rendered frame with a fresh read-only snapshot.
## In a race it comes from the Kart; in menus and lineups it is a parked-kart
## snapshot (DriverState.showroom) with only speed and steering filled in.
func driver_update(s: DriverState, _dt: float) -> void:
	state = s
