extends Control

## The hatch on the map's overlay (V5.4 A1): a region behind a need where a build is under way draws its
## tint in diagonal stripes, so the map says "behind, and the player has acted" without a second colour --
## a pattern the tone does not carry, which colour-blind and glanced-at readers get as well.
## A child of map_regions.gd, drawn from the parent's own meshes (draw_hatched), so the stripes cut the
## same triangles the solid fill would have painted. The shader is per canvas pixel, not per map unit: the
## stripe stays the same width under a zoom, the way a fill pattern does.

const PERIOD := 10.0
const CODE := """shader_type canvas_item;

uniform float period = 10.0;

void fragment() {
	COLOR.a *= step(fract((FRAGCOORD.x + FRAGCOORD.y) / period), 0.5);
}
"""

static var _material: ShaderMaterial

var overlay


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = shared_material()


static func shared_material() -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = CODE
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("period", PERIOD)
	return _material


func _draw() -> void:
	if overlay != null:
		overlay.draw_hatched(self)
