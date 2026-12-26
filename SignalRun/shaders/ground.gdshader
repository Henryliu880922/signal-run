shader_type spatial;
render_mode specular_schlick_ggx;
// 地面：草地慢慢變成道碴，靠近鐵軌的地方有鐵鏽的顏色。
// 流暢畫質會拿掉下面這一行，少讀幾張圖，也不算凹凸和反光。
#define DETAIL
// UV.x 是離本線中心的橫向距離，UV.y 是沿著軌道的距離，單位都是公尺。

uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ballast : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ballast_bumps : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform float opposite_x = 4.4;
uniform float bumps = 1.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 place = UV;
	float patches = texture(clouds, place / 50.0).r;
#ifdef DETAIL
	float detail = texture(clouds, place / 5.0).g;
#else
	float detail = 0.5;
#endif
	// 離道碴邊緣的距離，邊緣用雜訊打散。
	float edge = min(place.x + 5.2, opposite_x + 5.2 - place.x) + (detail - 0.5) * 2.2;
	float stones = smoothstep(-0.25, 0.35, edge);

	// 同一張草地用兩種大小疊在一起，遠看才不會有重複的格子。
	vec3 near_grass = texture(grass, place / 4.0).rgb;
#ifdef DETAIL
	vec3 far_grass = texture(grass, place.yx / 25.0).rgb;
#else
	vec3 far_grass = vec3(0.13, 0.16, 0.05) * (0.5 + patches);
#endif
	vec3 field = near_grass * (0.45 + far_grass * 2.0);
	field = mix(field, field * vec3(1.45, 1.22, 0.85), smoothstep(0.42, 0.72, patches));
	field *= vec3(0.74, 0.66, 0.70) * (0.8 + 0.4 * detail);

	vec3 rock = texture(ballast, place / 2.0).rgb * (0.82 + 0.4 * patches);
	float rail = min(abs(abs(place.x) - 0.535), abs(abs(place.x - opposite_x) - 0.535));
	rock = mix(rock, rock * vec3(1.05, 0.78, 0.6), 0.65 * (1.0 - smoothstep(0.05, 0.75, rail)));
	// 兩條鐵軌中間有列車滴下的油污。
	float middle = min(abs(place.x), abs(place.x - opposite_x));
	rock *= 1.0 - 0.28 * (1.0 - smoothstep(0.0, 0.3, middle));

	ALBEDO = mix(field, rock, stones) * (1.0 - 0.42 * wet);
#ifdef DETAIL
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(ballast_bumps, place / 2.0).rgb, stones);
	NORMAL_MAP_DEPTH = bumps;
	ROUGHNESS = mix(1.0, 0.55, wet * stones);
	SPECULAR = 0.25;
#else
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
#endif
}
