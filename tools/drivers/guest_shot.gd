extends "res://tools/char_shot.gd"
## Use --names=Pip,Mochi,Rook,Sol --views=sheet,hero with the usual char_shot arguments.
func _cdata(nm: String) -> Dictionary:
	for entry in preload("res://scripts/drivers/marquee.gd").GUESTS:
		if entry.name == nm:
			return entry.duplicate()
	return super(nm)
