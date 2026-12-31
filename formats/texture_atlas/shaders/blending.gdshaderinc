#include "blend_modes/additive.gdshaderinc"
#include "blend_modes/darken.gdshaderinc"
#include "blend_modes/difference.gdshaderinc"
#include "blend_modes/overlay.gdshaderinc"
#include "blend_modes/lighten.gdshaderinc"
#include "blend_modes/multiply.gdshaderinc"
#include "blend_modes/invert.gdshaderinc"
#include "blend_modes/screen.gdshaderinc"
#include "blend_modes/subtract.gdshaderinc"

const int BLEND_ALPHA = 1;
const int BLEND_ERASE = 4;
const int BLEND_NORMAL = 10;

instance uniform int blend_mode : hint_enum(
	"Additive",
	"Alpha",
	"Darken",
	"Difference",
	"Erase",
	"Hard Light",
	"Invert",
	"Layer", // Something something Flash / OpenFL I guess
	"Lighten",
	"Multiply",
	"Normal",
	"Overlay",
	"Screen",
	"Flash Shader", // Maybe if these are exported someone could make a translator? Idk
	"Subtract"
) = 10;

// most from https://godotshaders.com/snippet/blending-modes/
vec4 apply_blend_mode(vec4 color, vec4 screen_color) {
	if (blend_mode != BLEND_NORMAL) {
		switch (blend_mode) {
			case BLEND_ADD:
				color.rgb = blend_additive(color.rgb, screen_color.rgb);
				break;
			case BLEND_DARKEN:
				color.rgb = blend_darken(color.rgb, screen_color.rgb);
				break;
			case BLEND_DIFFERENCE:
				color.rgb = blend_difference(color.rgb, screen_color.rgb);
				break;
			case BLEND_HARD_LIGHT:
				color.rgb = blend_overlay(color.rgb, screen_color.rgb);
				break;
			case BLEND_INVERT:
				color.rgb = blend_invert(screen_color.rgb);
				break;
			case BLEND_LIGHTEN:
				color.rgb = blend_lighten(color.rgb, screen_color.rgb);
				break;
			case BLEND_MULTIPLY:
				color.rgb = blend_multiply(color.rgb, screen_color.rgb);
				break;
			case BLEND_OVERLAY:
				color.rgb = blend_overlay(screen_color.rgb, color.rgb);
				break;
			case BLEND_SCREEN:
				color.rgb = blend_screen(color.rgb, screen_color.rgb);
				break;
			case BLEND_SUBTRACT:
				color.rgb = blend_subtract(screen_color.rgb, color.rgb);
				break;
		}
	}

	return color;
}
