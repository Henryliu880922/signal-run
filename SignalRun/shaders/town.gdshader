shader_type spatial;
#define DETAIL
#ifdef DETAIL
render_mode specular_disabled;
#else
render_mode specular_disabled, vertex_lighting;
#endif
// 街道建築。顏色寫在頂點上，透明度那一格是「會不會亮」：1 是牆，0.5 是天黑才亮的窗戶，0 是招牌和燈。

uniform sampler2D grime : source_color, filter_linear_mipmap, repeat_enable;
// 天黑是 1，白天是 0。
uniform float night = 0.0;

// 原本的顏色太亮，陽光下會白成一片。
const float TONE = 0.78;
const vec3 WARM = vec3(1.0, 0.74, 0.42);

void vertex() {
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float is_window = step(0.25, COLOR.a) * step(COLOR.a, 0.75);
	float is_lamp = step(COLOR.a, 0.25);
	// 牆面加一點髒污，和遊戲裡其他東西的質感一致。
	ALBEDO = TONE * paint * mix(vec3(1.0), texture(grime, UV).rgb, 1.0 - max(is_window, is_lamp));
	ROUGHNESS = 0.9;
	EMISSION = paint * (is_window * WARM * 1.1 * night + is_lamp * mix(0.25, 1.2, night));
}
