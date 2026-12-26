shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
// 空中的雨：沿著落下方向的細線，永遠側面對著鏡頭，兩端淡出。自己的車廂裡面不畫。

uniform vec4 color : source_color = vec4(0.8, 0.85, 0.92, 0.4);
// 把位置換算成「離車頭多遠」，用來判斷是不是在車子裡面。
uniform mat4 to_car = mat4(1.0);
uniform float length_m = 0.6;

varying float near;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 along = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_eye = CAMERA_POSITION_WORLD - center;
	vec3 side = normalize(cross(along, to_eye));
	near = length(to_eye);
	// 太遠時不讓線細到看不見而閃爍。
	float width = max(0.007, near * 0.0011);
	vec3 place = center + side * VERTEX.x * width + along * VERTEX.y * length_m;
	vec3 car = (to_car * vec4(center, 1.0)).xyz;
	if (abs(car.x) < 1.6 && car.y < 3.95 && car.z > -1.0 && car.z < 82.0) {
		place = center;
		near = 0.0;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, 1.0);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float ends = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.65, UV.y);
	ALBEDO = color.rgb;
	ALPHA = color.a * across * ends * smoothstep(1.2, 3.5, near) * smoothstep(30.0, 14.0, near);
}
