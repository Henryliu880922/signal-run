shader_type spatial;
render_mode unshaded, cull_back;
// 海面：越遠越像天空的顏色，波紋慢慢移動。顏色跟著天氣和時間，由 Atmosphere 給。
// 流暢畫質會拿掉下面這一行，波紋只算一層。
#define DETAIL

uniform sampler2D ripples : repeat_enable, filter_linear_mipmap;
uniform vec3 horizon : source_color = vec3(0.78, 0.86, 0.92);
uniform vec3 deep : source_color = vec3(0.12, 0.30, 0.38);

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float wave = texture(ripples, place.xz / 34.0 + vec2(TIME * 0.012, TIME * 0.007)).r;
#ifdef DETAIL
	wave = mix(wave, texture(ripples, place.zx / 9.0 - vec2(TIME * 0.03, TIME * 0.018)).g, 0.45);
#endif
	// 越貼近水面看，反射的天空越多。
	float facing = clamp(abs((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y), 0.0, 1.0);
	float sky = pow(1.0 - facing, 5.0);
	vec3 color = mix(deep, horizon, clamp(sky * 0.85 + (wave - 0.5) * 0.55, 0.03, 0.95));
	ALBEDO = color + horizon * smoothstep(0.72, 0.86, wave) * 0.35;
}
