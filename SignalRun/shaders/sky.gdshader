shader_type sky;
// 天空：漸層、雲、太陽、夜晚的星星，還有地平線上的遠山。
// 流暢畫質會拿掉下面這一行，雲和山的細節少一點。
#define DETAIL
// 雲不會動，手機就不用一直重算反光。

uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 top_color : source_color;
uniform vec3 horizon_color : source_color;
uniform vec3 cloud_light : source_color;
uniform vec3 cloud_shade : source_color;
uniform vec3 mountain_color : source_color;
uniform vec3 ground_color : source_color;
uniform vec3 sun_color : source_color;
uniform float sun_strength = 1.0;
// 0 是沒有雲，1 是整片都是雲。
uniform float cover : hint_range(0.0, 1.0) = 0.4;
uniform float stars : hint_range(0.0, 1.0) = 0.0;

float noise_at(vec2 place) {
	return textureLod(clouds, place, 0.0).r;
}

float ridge(float turn, float seed, float low, float high) {
#ifdef DETAIL
	float shape = noise_at(vec2(turn * 3.0, seed)) * 0.65 + noise_at(vec2(turn * 11.0, seed + 0.3)) * 0.25 + noise_at(vec2(turn * 37.0, seed + 0.6)) * 0.1;
#else
	float shape = noise_at(vec2(turn * 7.0, seed));
#endif
	return mix(low, high, smoothstep(0.25, 0.75, shape));
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	vec3 color = mix(horizon_color, top_color, 1.0 - pow(1.0 - up, 3.5));

	if (LIGHT0_ENABLED) {
		float facing = max(dot(dir, LIGHT0_DIRECTION), 0.0);
		color += sun_color * sun_strength * (pow(facing, 8.0) * 0.12 + pow(facing, 180.0) * 0.45);
		color += sun_color * sun_strength * smoothstep(0.99985, 0.99994, facing) * 6.0;
	}
	if (stars > 0.0 && !AT_CUBEMAP_PASS) {
		vec3 cell = floor(dir * 220.0);
		float pick = fract(sin(dot(cell, vec3(12.989, 78.233, 37.719))) * 43758.5453);
		float size = length(fract(dir * 220.0) - 0.5);
		color += stars * step(0.9965, pick) * smoothstep(0.45, 0.1, size) * smoothstep(0.02, 0.35, dir.y) * fract(pick * 977.0);
	}
	if (dir.y > 0.0) {
		vec2 place = dir.xz / (dir.y + 0.12);
		float wide = noise_at(place * 0.055);
#ifdef DETAIL
		float shape = wide * 0.62 + noise_at(place * 0.17 + 0.37) * 0.26 + noise_at(place * 0.55 + 0.71) * 0.12;
#else
		float shape = wide * 0.7 + noise_at(place * 0.25 + 0.37) * 0.3;
#endif
		float limit = mix(0.72, 0.18, cover);
		float cloud = smoothstep(limit, limit + 0.2, shape);
		// 朝太陽那一側比較亮，厚的地方底部比較暗。
#ifdef DETAIL
		float beside = noise_at((place + vec2(0.5, 0.3)) * 0.055);
#else
		float beside = wide;
#endif
		float bright = clamp(0.62 + (wide - beside) * 1.6 - (shape - limit) * 0.7, 0.0, 1.0);
		color = mix(color, mix(cloud_shade, cloud_light, bright), cloud * smoothstep(0.0, 0.16, dir.y));
	}
	float turn = atan(dir.x, -dir.z) / TAU;
	float width = 0.0016;
	float far_ridge = ridge(turn, 0.13, 0.018, 0.085);
	float near_ridge = ridge(turn, 0.57, 0.004, 0.042);
	color = mix(color, mix(horizon_color, mountain_color, 0.42), 1.0 - smoothstep(far_ridge - width, far_ridge + width, dir.y));
	color = mix(color, mix(horizon_color, mountain_color, 0.75), 1.0 - smoothstep(near_ridge - width, near_ridge + width, dir.y));
	color = mix(color, ground_color, 1.0 - smoothstep(-0.03, 0.0, dir.y));
	COLOR = color;
}
