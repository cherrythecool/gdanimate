@tool
class_name AnimateSymbolInstance
extends RefCounted
## Runtime handle for an active nested symbol instance inside an [AnimateSymbol2D].
##
## Exposes metadata, timeline-computed defaults, frame and transform overrides,
## and an optional dedicated [RenderingServer] canvas item [RID] for custom
## shaders, materials, modulation, visibility, or z-ordering.
## [br][br]
## Instances are managed and reused per path by their owning [AnimateSymbol2D]
## and cleared when the owner changes [member AnimateSymbol2D.symbol] or
## [member AnimateSymbol2D.symbol_library_index].


## Unique path identifying this instance within the root symbol (eg: [code]"Idle/10:0"[/code]).
var path: String:
	get:
		return _path

## Name of the referenced child symbol.
var symbol: StringName = &""

## Name of the parent layer containing this instance.
var layer_name: StringName = &""

## Index of the parent layer within the parent symbol's layer list.
var layer_index: int = -1

## Index of this element within the parent layer's keyframe element list.
var element_index: int = -1

## Total frame count of [member symbol].
var length: int = 0

## [code]true[/code] if this instance is present on the owner's current frame.
var active: bool:
	get:
		return _active

## Timeline-computed frame index before any override is applied.
var base_frame: int = 0

## Timeline-computed local [Transform2D] before any override or offset is applied.
var base_transform: Transform2D = Transform2D.IDENTITY

## Accumulated [Transform2D] in the owning [AnimateSymbol2D]'s local 2D space.
var canvas_transform: Transform2D = Transform2D.IDENTITY

## Current frame index of this instance. Assigning sets a frame override until
## [method reset_frame] or [method reset] is called.
var frame: int:
	get:
		if _has_frame_override:
			return clampi(_frame_override, 0, maxi(length - 1, 0)) if length > 0 else maxi(_frame_override, 0)
		
		return base_frame
	set(value):
		var clamped := clampi(value, 0, maxi(length - 1, 0)) if length > 0 else maxi(value, 0)
		if _has_frame_override and _frame_override == clamped:
			return

		_has_frame_override = true
		_frame_override = clamped
		_notify_changed()

## Local [Transform2D] of this instance before [member transform_offset].
## Assigning sets a direct transform override until [method reset_transform]
## or [method reset] is called.
var transform: Transform2D:
	get:
		return _transform_override if _has_transform_override else base_transform
	
	set(value):
		if _has_transform_override and _transform_override == value:
			return

		_has_transform_override = true
		_transform_override = value
		_notify_changed()

## Relative [Transform2D] offset applied after [member transform]
## (i.e. [code]transform * transform_offset[/code]).
var transform_offset: Transform2D:
	get:
		return _transform_offset
	
	set(value):
		if _transform_offset == value:
			return

		_transform_offset = value
		_notify_changed()

## The dedicated [RenderingServer] canvas item [RID] for this instance.
## Accessing this property creates the canvas item and queues a redraw.
var rid: RID:
	get:
		return get_canvas_item()

var _owner: WeakRef = null
var _path: String = ""
var _active: bool = false
var _has_frame_override: bool = false
var _frame_override: int = 0
var _has_transform_override: bool = false
var _transform_override: Transform2D = Transform2D.IDENTITY
var _transform_offset: Transform2D = Transform2D.IDENTITY
var _rid: RID = RID()


func _init(owner: AnimateSymbol2D = null, instance_path: String = "") -> void:
	if is_instance_valid(owner):
		_owner = weakref(owner)
	_path = instance_path


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rid.is_valid():
		RenderingServer.canvas_item_clear(_rid)
		RenderingServer.free_rid(_rid)
		_rid = RID()


## Returns the dedicated [RenderingServer] canvas item [RID] for this instance,
## creating it and queuing a redraw on the owning [AnimateSymbol2D] if needed.
func get_canvas_item() -> RID:
	if not _rid.is_valid():
		_rid = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_interpolated(_rid, false)

		if _owner != null:
			var owner := _owner.get_ref() as AnimateSymbol2D
			if is_instance_valid(owner):
				RenderingServer.canvas_item_set_visibility_layer(_rid, owner.visibility_layer)
		
		_notify_changed()

	return _rid


## Returns [code]true[/code] if a dedicated canvas item [RID] has been created for this instance.
func has_canvas_item() -> bool:
	return _rid.is_valid()


## Returns the combined effective local transform ([code]transform * transform_offset[/code]).
func get_effective_transform() -> Transform2D:
	return transform * _transform_offset


## Returns the effective frame index given a timeline [param default_frame] and [param symbol_length].
func get_effective_frame(default_frame: int, symbol_length: int) -> int:
	if _has_frame_override:
		return clampi(_frame_override, 0, maxi(symbol_length - 1, 0)) if symbol_length > 0 else 0
	
	return default_frame


## Returns [code]true[/code] if a frame override is currently set.
func has_frame_override() -> bool:
	return _has_frame_override


## Returns [code]true[/code] if a transform override or non-identity offset is currently set.
func has_transform_override() -> bool:
	return _has_transform_override or _transform_offset != Transform2D.IDENTITY


## Clears any frame override so this instance follows the timeline again.
func reset_frame() -> void:
	if not _has_frame_override:
		return

	_has_frame_override = false
	_frame_override = 0
	_notify_changed()


## Clears any transform override and offset so this instance follows the timeline again.
func reset_transform() -> void:
	if not (_has_transform_override or _transform_offset != Transform2D.IDENTITY):
		return

	_has_transform_override = false
	_transform_override = Transform2D.IDENTITY
	_transform_offset = Transform2D.IDENTITY
	_notify_changed()


## Clears all frame and transform overrides on this instance.
func reset() -> void:
	if not (has_frame_override() or has_transform_override()):
		return

	_has_frame_override = false
	_frame_override = 0
	_has_transform_override = false
	_transform_override = Transform2D.IDENTITY
	_transform_offset = Transform2D.IDENTITY
	_notify_changed()


func _update_state(
	p_symbol: StringName,
	p_layer_name: StringName,
	p_layer_index: int,
	p_element_index: int,
	p_length: int,
	p_base_frame: int,
	p_base_transform: Transform2D,
	p_parent_canvas_transform: Transform2D,
) -> Transform2D:
	symbol = p_symbol
	layer_name = p_layer_name
	layer_index = p_layer_index
	element_index = p_element_index
	length = p_length
	base_frame = p_base_frame
	base_transform = p_base_transform
	_active = true

	var effective := get_effective_transform()
	canvas_transform = p_parent_canvas_transform * effective
	return effective


func _detach_rid() -> void:
	if _rid.is_valid():
		RenderingServer.canvas_item_set_parent(_rid, RID())


func _free_rid() -> void:
	if _rid.is_valid():
		RenderingServer.canvas_item_clear(_rid)
		RenderingServer.free_rid(_rid)
		_rid = RID()


func _notify_changed() -> void:
	if _owner == null:
		return

	var owner := _owner.get_ref() as AnimateSymbol2D
	if is_instance_valid(owner):
		owner._on_symbol_instance_changed()
