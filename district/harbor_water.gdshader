shader_type spatial;
render_mode cull_disabled;

varying vec2 surface_position;

void vertex() {
	surface_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float swell = sin(surface_position.x * 0.38 + surface_position.y * 1.45 + TIME * 0.73);
	float ripple = sin(surface_position.x * 1.48 - surface_position.y * 2.3 + TIME * 1.1);
	float chop = sin(surface_position.y * 5.0 + surface_position.x * 0.8 - TIME * 1.6);
	float crest = smoothstep(0.48, 1.0, swell * 0.59 + ripple * 0.28 + chop * 0.13);
	ALBEDO = mix(vec3(0.012, 0.038, 0.061), vec3(0.026, 0.13, 0.16), crest);
	EMISSION = vec3(0.01, 0.029, 0.041) + vec3(0.015, 0.046, 0.055) * crest;
	ROUGHNESS = 0.42 - crest * 0.12;
	METALLIC = 0.24;
}
