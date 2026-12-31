@tool
@abstract
class_name TextureAtlasFrameElement
extends Resource


@export var rect := Rect2()
@export var visible := true


@abstract
func calculate_rect(data: Dictionary[StringName, Variant]) -> void
