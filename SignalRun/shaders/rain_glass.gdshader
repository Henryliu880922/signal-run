shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 玻璃上的雨滴。每一滴像小透鏡，映出上下左右相反的窗外景色。
// 有大小不一、不動的水珠，也有太重而滑下來的水滴，滑過的地方會留下一串小水珠。
// 雨刷掃過的地方會變乾淨，之後雨滴再慢慢變多。UV 的單位是公尺，原點在玻璃左下角。
// 流暢畫質會拿掉下面這一行：水滴改讀畫好的圖，顏色用天空的，手機畫起來輕很多。
#define DETAIL

// 玻璃現在有多濕：0 是乾的，1 是一直在下雨。
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform float clock_s = 0.0;
// 玻璃內側的霧氣，雨刷刮不掉，要開除霧。
uniform float mist : hint_range(0.0, 1.0) = 0.0;
// 水滴一共往下流了幾公尺。車速快時風會把水滴往上推，這個數字就變慢或倒退。
uniform float flow_m = 0.0;
// 現在流動的速度，正的是往下，-1 到 1。
uniform float flow_now = 1.0;
// 側面的窗戶，行駛時水滴往車尾斜著流。
uniform float slant = 0.0;
// 雨刷來回一次的進度，0 是停在下面。
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float cycle_s = 1.5;
// 雨刷已經連續刷了幾秒、刷之前停了幾秒、現在停了幾秒。
uniform float running_s = 0.0;
uniform float before_s = 99.0;
uniform float parked_s = 99.0;
uniform vec2 pivot_a = vec2(0.33, 0.0);
uniform vec2 pivot_b = vec2(1.18, 0.0);
// 0 代表這片玻璃沒有雨刷。
uniform float reach_m = 0.0;
uniform float swing = 1.9;
uniform vec3 light : source_color = vec3(0.8);
#ifdef DETAIL
uniform sampler2D view : hint_screen_texture, repeat_disable, filter_linear;
#else
// 由 tools/make_rain.py 畫的：紅綠是滴內的位置，藍是亂數，透明度 0.5 是水滴邊緣。
uniform sampler2D drops : repeat_enable, filter_linear_mipmap;
uniform sampler2D runs : repeat_enable, filter_linear;
#endif

const float FALL_M = 1.1;

// 雨刷經過這個位置之後過了幾秒。掃不到的地方當作很久。
float since_wiped(vec2 place, vec2 pivot) {
	if (reach_m <= 0.0) {
		return 99.0;
	}
	vec2 arm = place - pivot;
	float reach = length(arm);
	float angle = atan(arm.y, arm.x);
	if (reach > reach_m || reach < 0.13 || angle > swing || angle < 0.02) {
		return 99.0;
	}
	float going = acos(clamp(1.0 - 2.0 * angle / swing, -1.0, 1.0)) / TAU;
	float ago = min(fract(phase - going), fract(phase + going)) * cycle_s;
	if (ago > running_s) {
		ago = running_s + before_s;
	}
	return ago + parked_s;
}

vec3 random3(vec2 cell) {
	vec3 mixed = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	mixed += dot(mixed, mixed.yxz + 33.33);
	return fract((mixed.xxy + mixed.yzz) * mixed.zyx);
}

#ifdef DETAIL
// 不動的水珠。回傳滴內的位置（邊緣是 1）和濃度。turn 讓每一層的格子方向不同，才看不出排列。
vec3 beads(vec2 place, float cell_m, float share, float dry_s, float seed, float turn) {
	mat2 tilt = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	vec2 grid = tilt * place / cell_m;
	vec2 cell = floor(grid);
	vec3 pick = random3(cell + seed);
	// 每一滴隔一段時間會被新的雨打掉，換成另一滴。
	float turns = clock_s / (9.0 + 14.0 * pick.y) + pick.z;
	float age = fract(turns);
	pick = random3(cell + seed + 17.0 * mod(floor(turns), 64.0));
	vec3 more = random3(cell.yx + seed + 5.0 + floor(turns));
	float radius = mix(0.09, 0.27, more.x * more.x);
	vec2 center = radius + 0.04 + (0.92 - 2.0 * radius) * pick.xy;
	vec2 inside = transpose(tilt) * (fract(grid) - center);
	float around = atan(inside.y, inside.x);
	// 不是正圓，稍微歪一點。
	radius *= 1.0 + 0.13 * sin(2.0 * around + more.y * TAU) + 0.08 * sin(3.0 * around + more.z * TAU);
	float grown = smoothstep(0.0, 0.02, age) * (1.0 - smoothstep(0.93, 1.0, age));
	grown *= clamp((dry_s - pick.z * 6.0) / 0.5, 0.0, 1.0);
	vec2 spot = inside / max(radius * sqrt(grown), 0.001);
	float there = step(more.y * 0.61 + more.z * 0.39, share * wet) * step(0.02, grown);
	return vec3(spot, there * smoothstep(1.0, 0.86, length(spot)));
}

// 往下滑的水滴：每一直行一滴，路徑微微彎曲。回傳滴內的位置、濃度，以及這裡的水珠被帶走多少。
vec4 runner(vec2 place, float column_m, float dry_s, float seed) {
	float column = floor(place.x / column_m);
	vec3 pick = random3(vec2(column, seed));
	vec3 more = random3(vec2(seed, column + 9.0));
	float travel = flow_m * (0.45 + 0.9 * pick.x) + pick.y * 40.0;
	// 走走停停。
	travel += 0.022 * sin(travel * 23.0 + pick.z * TAU) + 0.011 * sin(travel * 61.0);
	float lap = floor(travel / FALL_M);
	vec3 lucky = random3(vec2(column + seed, lap));
	float head = FALL_M - fract(travel / FALL_M) * FALL_M - 0.05;
	float path = (column + 0.5) * column_m + (lucky.x - 0.5) * column_m * 0.45;
	path += column_m * (0.11 * sin(place.y * 19.0 + lucky.y * TAU) + 0.06 * sin(place.y * 47.0 + lucky.z * TAU));
	float there = step(more.y, 0.8 * wet) * step(lucky.z, 0.75) * smoothstep(0.2, 1.4, dry_s);
	float radius = mix(0.0042, 0.0075, lucky.y);
	vec2 inside = vec2(place.x - path, place.y - head);
	// 滑過來的那一側比較尖。
	float back = inside.y * sign(flow_now);
	vec2 shape = vec2(inside.x * (1.0 + max(back, 0.0) * 45.0), inside.y * (back > 0.0 ? 0.55 : 1.0));
	vec2 spot = shape / radius;
	float solid = smoothstep(1.0, 0.86, length(spot));
	// 後面留下的一串小水珠，越遠越小。
	float left_behind = 0.34 * abs(flow_now);
	float fade = clamp(1.0 - back / max(left_behind, 0.001), 0.0, 1.0) * step(radius, back);
	float step_m = 0.0125;
	float knot = floor(place.y / step_m);
	vec3 bit = random3(vec2(knot, column + seed + lap));
	float small = radius * (0.22 + 0.42 * bit.x) * sqrt(fade) * step(bit.y, 0.7);
	vec2 bead = vec2(place.x - path - (bit.z - 0.5) * radius * 0.7, place.y - (knot + 0.3 + 0.4 * bit.y) * step_m) / max(small, 0.0001);
	float beaded = smoothstep(1.0, 0.8, length(bead)) * step(0.0004, small);
	float swept = there * fade * smoothstep(radius * 1.5, radius * 0.9, abs(inside.x));
	return solid > 0.01 ? vec4(spot, solid * there, 1.0 * there) : vec4(bead, beaded * there, swept);
}

#else
const float DROPS_M = 0.528;
const float COLUMN_M = 0.1375;

// 不動的水珠，每一滴輪流消失再長出來。
vec3 painted_beads(vec2 place, float dry_s) {
	vec4 found = texture(drops, vec2(place.x * 0.88 - place.y * 0.47, -place.x * 0.47 - place.y * 0.88) / DROPS_M);
	float age = fract(clock_s / 16.0 + found.b);
	float grown = min(smoothstep(0.0, 0.03, age), smoothstep(1.0, 0.95, age));
	grown *= clamp((dry_s - fract(found.b * 7.31) * 6.0) * 2.0, 0.0, 1.0) * step(fract(found.b * 13.7), 0.75 * wet);
	vec2 spot = found.rg * 2.0 - 1.0;
	spot = vec2(spot.x * 0.88 + spot.y * 0.47, spot.y * 0.88 - spot.x * 0.47);
	return vec3(spot, smoothstep(1.0 - 0.5 * grown, 1.07 - 0.5 * grown, found.a) * step(0.02, grown));
}

// 往下滑的水滴，每一直行的速度和起點不同。
vec4 painted_runner(vec2 place, float dry_s) {
	float column = floor(place.x / COLUMN_M);
	vec3 pick = random3(vec2(column, 3.0));
	float travel = flow_m * (0.45 + 0.9 * pick.x) + pick.y * 40.0;
	travel += 0.022 * sin(travel * 23.0 + pick.z * TAU);
	float along = place.y + travel;
	vec4 found = textureLod(runs, vec2(place.x / COLUMN_M * 0.25, (flow_now < 0.0 ? along : -along) / FALL_M), 0.0);
	float there = wet * smoothstep(0.2, 1.4, dry_s);
	vec2 spot = found.rg * 2.0 - 1.0;
	spot.y *= flow_now < 0.0 ? -1.0 : 1.0;
	return vec4(spot, smoothstep(0.5, 0.57, found.a) * there, found.b * there * min(abs(flow_now) * 2.0, 1.0));
}
#endif

void fragment() {
	float dry_s = min(since_wiped(UV, pivot_a), since_wiped(UV, pivot_b));
	vec2 place = vec2(UV.x + UV.y * slant, UV.y);
#ifdef DETAIL
	vec4 near = runner(place, 0.074, dry_s, 3.0);
	vec4 far = runner(place + vec2(0.031, 0.4), 0.118, dry_s, 57.0);
	vec4 run = near.z > 0.02 ? near : far;
	float kept = 1.0 - max(near.w, far.w);
	vec3 large = beads(UV, 0.044, 0.42, dry_s, 41.0, 0.5);
	vec3 middle = beads(UV, 0.021, 0.47, dry_s, 11.0, -0.9);
	vec3 small = beads(UV, 0.0095, 0.48, dry_s, 77.0, 1.3);
	vec3 drop = large.z > 0.02 ? large : (middle.z > 0.02 ? middle : small);
#else
	vec4 run = painted_runner(place, dry_s);
	float kept = 1.0 - run.w;
	vec3 drop = painted_beads(UV, dry_s);
#endif
	drop.z *= kept;
	if (run.z > 0.02) {
		drop = run.xyz;
	}
	float out_m = min(length(drop.xy), 1.0);
	// 水滴裡的景色上下左右相反，越靠邊緣彎得越多。
	vec2 bend = drop.xy * (0.35 + 0.65 * out_m * out_m);
#ifdef DETAIL
	float wide = VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	vec3 seen = texture(view, clamp(SCREEN_UV + vec2(-bend.x * wide, bend.y) * 0.075, vec2(0.002), vec2(0.998))).rgb;
	seen = mix(seen, light, 0.10);
#else
	vec3 seen = light * mix(0.42, 0.98, smoothstep(0.6, -0.7, drop.y));
#endif
	// 上緣一道暗邊，下緣透出天光，左上角一點反光。
	float rim = smoothstep(0.62, 1.0, out_m);
	vec3 water = seen * (1.0 - 0.5 * rim * smoothstep(-0.5, 0.8, drop.y));
	water += light * 0.22 * rim * smoothstep(0.1, -0.9, drop.y);
	water += light * 0.55 * smoothstep(0.30, 0.05, length(drop.xy - vec2(-0.32, 0.45)));
	// 沒刷的地方有一層很薄的水膜，水滴滑過的地方比較清楚。
	float film = wet * 0.13 * clamp(dry_s / 6.0, 0.0, 1.0) * (0.35 + 0.65 * kept);
	float cover = clamp(drop.z, 0.0, 1.0) * 0.94;
	float total = cover + film * (1.0 - cover);
	vec3 outside = mix(light * 0.85, water, clamp(cover / max(total, 0.001), 0.0, 1.0));
	float haze = 0.62 * mist * smoothstep(0.0, 0.5, mist + 0.22 - 0.5 * UV.y);
	float shown = haze + total * (1.0 - haze);
	ALBEDO = mix(outside, light * 0.8, haze / max(shown, 0.001));
	ALPHA = shown;
}
