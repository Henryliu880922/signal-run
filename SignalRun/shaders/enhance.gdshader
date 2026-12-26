shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 畫質增強：把縮小畫的 3D 畫面放大到螢幕的解析度。順著邊緣的方向放大，斜線不會變成鋸齒，也不會糊掉，再把細節加強。
// 放大的算法是 AMD FidelityFX Super Resolution 1.0（Copyright (c) 2021 Advanced Micro Devices, Inc.，MIT 授權）的 EASU。
// 介面畫在這一層上面，不受影響。
//
// Copyright (c) 2021 Advanced Micro Devices, Inc. All rights reserved.
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
// 3D 畫面實際畫了幾點。
uniform vec2 drawn = vec2(1280.0, 720.0);
uniform float sharp = 0.5;
uniform float color_boost = 1.1;
uniform float contrast = 0.2;

const vec3 BRIGHT = vec3(0.299, 0.587, 0.114);

vec3 at(vec2 spot) {
	return textureLod(screen, (clamp(spot, vec2(0.0), drawn - 1.0) + 0.5) / drawn, 0.0).rgb;
}

// 一個點和上下左右的明暗，累積出邊緣的方向和明顯程度。
void look(inout vec2 dir, inout float len, float w, float up, float left, float mid, float right, float down) {
	float change = right - left;
	float steep = max(abs(right - mid), abs(mid - left));
	dir.x += change * w;
	float part = clamp(abs(change) / max(steep, 0.0001), 0.0, 1.0);
	len += part * part * w;
	change = down - up;
	steep = max(abs(down - mid), abs(mid - up));
	dir.y += change * w;
	part = clamp(abs(change) / max(steep, 0.0001), 0.0, 1.0);
	len += part * part * w;
}

void add(inout vec3 total, inout float weight, vec2 off, vec2 dir, vec2 stretch, float lobe, float limit, vec3 color) {
	vec2 v = vec2(dot(off, dir), dot(off, vec2(-dir.y, dir.x))) * stretch;
	float d2 = min(dot(v, v), limit);
	float wide = 0.4 * d2 - 1.0;
	float narrow = lobe * d2 - 1.0;
	wide = 1.5625 * wide * wide - 0.5625;
	float w = wide * narrow * narrow;
	total += color * w;
	weight += w;
}

void fragment() {
	vec2 pp = SCREEN_UV * drawn - 0.5;
	vec2 base = floor(pp);
	pp -= base;
	//    b c
	//  e f g h
	//  i j k l
	//    n o
	vec3 b = at(base + vec2(0.0, -1.0));
	vec3 c = at(base + vec2(1.0, -1.0));
	vec3 e = at(base + vec2(-1.0, 0.0));
	vec3 f = at(base);
	vec3 g = at(base + vec2(1.0, 0.0));
	vec3 h = at(base + vec2(2.0, 0.0));
	vec3 i = at(base + vec2(-1.0, 1.0));
	vec3 j = at(base + vec2(0.0, 1.0));
	vec3 k = at(base + vec2(1.0, 1.0));
	vec3 l = at(base + vec2(2.0, 1.0));
	vec3 n = at(base + vec2(0.0, 2.0));
	vec3 o = at(base + vec2(1.0, 2.0));
	float fl = dot(f, BRIGHT);
	float gl = dot(g, BRIGHT);
	float jl = dot(j, BRIGHT);
	float kl = dot(k, BRIGHT);

	vec2 dir = vec2(0.0);
	float len = 0.0;
	look(dir, len, (1.0 - pp.x) * (1.0 - pp.y), dot(b, BRIGHT), dot(e, BRIGHT), fl, gl, jl);
	look(dir, len, pp.x * (1.0 - pp.y), dot(c, BRIGHT), fl, gl, dot(h, BRIGHT), kl);
	look(dir, len, (1.0 - pp.x) * pp.y, fl, dot(i, BRIGHT), jl, kl, dot(n, BRIGHT));
	look(dir, len, pp.x * pp.y, gl, jl, kl, dot(l, BRIGHT), dot(o, BRIGHT));
	float size = dot(dir, dir);
	dir = size < 0.00003 ? vec2(1.0, 0.0) : dir * inversesqrt(size);
	len = len * len * 0.25;
	vec2 stretch = vec2(1.0 + (1.0 / max(abs(dir.x), abs(dir.y)) - 1.0) * len, 1.0 - 0.5 * len);
	float lobe = 0.5 - 0.29 * len;
	float limit = 1.0 / lobe;

	vec3 total = vec3(0.0);
	float weight = 0.0;
	add(total, weight, vec2(0.0, -1.0) - pp, dir, stretch, lobe, limit, b);
	add(total, weight, vec2(1.0, -1.0) - pp, dir, stretch, lobe, limit, c);
	add(total, weight, vec2(-1.0, 1.0) - pp, dir, stretch, lobe, limit, i);
	add(total, weight, vec2(0.0, 1.0) - pp, dir, stretch, lobe, limit, j);
	add(total, weight, -pp, dir, stretch, lobe, limit, f);
	add(total, weight, vec2(-1.0, 0.0) - pp, dir, stretch, lobe, limit, e);
	add(total, weight, vec2(1.0, 1.0) - pp, dir, stretch, lobe, limit, k);
	add(total, weight, vec2(2.0, 1.0) - pp, dir, stretch, lobe, limit, l);
	add(total, weight, vec2(2.0, 0.0) - pp, dir, stretch, lobe, limit, h);
	add(total, weight, vec2(1.0, 0.0) - pp, dir, stretch, lobe, limit, g);
	add(total, weight, vec2(1.0, 2.0) - pp, dir, stretch, lobe, limit, o);
	add(total, weight, vec2(0.0, 2.0) - pp, dir, stretch, lobe, limit, n);
	vec3 low = min(min(f, g), min(j, k));
	vec3 high = max(max(f, g), max(j, k));
	vec3 color = clamp(total / weight, low, high);

	// 和周圍的平均差多少就再多拉開一些。只能比附近最亮、最暗的再多一點，邊緣才不會有白邊。
	vec3 around = (b + c + e + f + g + h + i + j + k + l + n + o) / 12.0;
	vec3 room = (high - low) * 0.12;
	color = clamp(color + (color - around) * sharp, low - room, high + room);
	color = clamp(mix(vec3(dot(color, BRIGHT)), color, color_boost), vec3(0.0), vec3(1.0));
	// 暗的更暗、亮的更亮，全黑和全白不變。
	COLOR = vec4(mix(color, color * color * (3.0 - 2.0 * color), contrast), 1.0);
}
