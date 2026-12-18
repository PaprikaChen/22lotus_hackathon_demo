shader_type canvas_item;
#include "res://assets/shaders/dream_paint.gdshaderinc"
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	COLOR = dream_paint(COLOR, tint, UV, SCREEN_UV);
}
