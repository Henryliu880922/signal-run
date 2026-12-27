shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// 駕駛台上的零件。光從前窗的上方照進來，金屬會映出明亮的天空和暗色的地面。
// 光線直接用角度算，不靠場景裡的燈，所以圓弧和倒角很明顯，手機畫起來也輕。
// 頂點顏色是零件的顏色，透明度那一格放的是「有多像金屬」。

uniform sampler2D picture : source_color, hint_default_white, filter_linear_mipmap;
// 窗外照進來的光。
uniform vec3 daylight = vec3(1.0);
// 儀表燈和室內燈，天黑時也看得到零件。
uniform float lamp = 0.1;

const vec3 KEY = vec3(-0.35, 0.80, 0.49);

void vertex() {
	COLOR.rgb = pow(COLOR.rgb, vec3(1.5));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 seen = reflect(-VIEW, n);
	float metal = COLOR.a;
	float key = max(dot(n, KEY), 0.0);
	vec3 paint = COLOR.rgb * texture(picture, UV).rgb;
	float form = 0.42 + 0.75 * key;
	// 金屬：上面映天空，中間一條暗的地平線，下面是駕駛台的反光。
	float sky = smoothstep(0.02, 0.45, seen.y) * (1.0 - 0.45 * smoothstep(0.55, 0.95, seen.y));
	float ground = 0.22 * smoothstep(0.05, -0.5, seen.y);
	vec3 mirror = paint * (0.10 + (0.75 + 0.45 * key) * sky + ground);
	// 塗漆和塑膠：窗戶在上緣留下一點亮光。
	float shine = pow(max(dot(seen, KEY), 0.0), 26.0) * 0.14;
	vec3 color = mix(paint * form + shine, mirror, metal);
	ALBEDO = color * daylight + color * lamp * vec3(1.0, 0.95, 0.86);
}
