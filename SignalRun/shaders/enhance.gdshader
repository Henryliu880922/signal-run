shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 畫質增強：把 3D 畫面的鋸齒磨平、細節變清楚，顏色和明暗更分明。介面畫在這一層上面，不受影響。

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
// 3D 畫面的一點有多大。畫質較低時 3D 畫面會放大，要依放大後的大小來取鄰近的點。
uniform vec2 step_uv = vec2(0.001);
uniform float sharp = 0.5;
uniform float color_boost = 1.1;
uniform float contrast = 0.2;

const vec3 BRIGHT = vec3(0.299, 0.587, 0.114);
// 沿著邊緣最多抹開幾點。
const float SMEAR = 3.0;

void fragment() {
	vec3 here = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 c1 = textureLod(screen, SCREEN_UV + step_uv * vec2(-0.5, -0.5), 0.0).rgb;
	vec3 c2 = textureLod(screen, SCREEN_UV + step_uv * vec2(0.5, -0.5), 0.0).rgb;
	vec3 c3 = textureLod(screen, SCREEN_UV + step_uv * vec2(-0.5, 0.5), 0.0).rgb;
	vec3 c4 = textureLod(screen, SCREEN_UV + step_uv * vec2(0.5, 0.5), 0.0).rgb;
	float l0 = dot(here, BRIGHT);
	vec4 l = vec4(dot(c1, BRIGHT), dot(c2, BRIGHT), dot(c3, BRIGHT), dot(c4, BRIGHT));
	float low = min(l0, min(min(l.x, l.y), min(l.z, l.w)));
	float high = max(l0, max(max(l.x, l.y), max(l.z, l.w)));
	// 0 是平坦的地方，1 是明顯的邊緣。
	float edge = smoothstep(0.06, 0.2, (high - low) / max(high, 0.15));

	// 找出邊緣的走向，順著走向平均，鋸齒就會變平。
	vec2 along = vec2(l.z + l.w - l.x - l.y, l.x + l.z - l.y - l.w);
	along /= min(abs(along.x), abs(along.y)) + 0.02;
	along = clamp(along, vec2(-SMEAR), vec2(SMEAR)) * step_uv;
	vec3 near_mix = 0.5 * (textureLod(screen, SCREEN_UV - along * 0.1667, 0.0).rgb + textureLod(screen, SCREEN_UV + along * 0.1667, 0.0).rgb);
	vec3 far_mix = near_mix * 0.5 + 0.25 * (textureLod(screen, SCREEN_UV - along * 0.5, 0.0).rgb + textureLod(screen, SCREEN_UV + along * 0.5, 0.0).rgb);
	float far_l = dot(far_mix, BRIGHT);
	vec3 smoothed = far_l < low || far_l > high ? near_mix : far_mix;

	// 不是邊緣的地方把細節加強。
	vec3 crisp = here + (here - (c1 + c2 + c3 + c4) * 0.25) * sharp;
	vec3 color = mix(crisp, smoothed, edge);
	color = clamp(mix(vec3(dot(color, BRIGHT)), color, color_boost), vec3(0.0), vec3(1.0));
	// 暗的更暗、亮的更亮，全黑和全白不變。
	COLOR = vec4(mix(color, color * color * (3.0 - 2.0 * color), contrast), 1.0);
}
