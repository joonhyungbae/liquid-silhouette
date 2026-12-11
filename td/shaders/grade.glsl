// Final composite + grade.
// in0: liquid (premultiplied HDR RGBA)   in1: bloom of liquid
uniform vec4 uBgTop;   // rgb = background colour at top
uniform vec4 uBgBot;   // rgb = background colour at bottom, w = backlight glow behind figure
uniform vec4 uPost;    // x = exposure, y = bloom amount, z = vignette, w = film grain
uniform vec4 uMisc;    // x = chromatic aberration (px), y = time, z = idle amount, w = idle breathing strength

out vec4 fragColor;

vec3 aces(vec3 x)
{
	const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
	return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void main()
{
	vec2 uv = vUV.st;
	vec2 texel = uTD2DInfos[0].res.xy;
	vec2 dir = uv - 0.5;

	// chromatic aberration on the liquid only, growing toward the frame edge
	vec2 ca = dir * texel * uMisc.x * 2.0;
	vec4 lg = texture(sTD2DInputs[0], uv);
	float lr = texture(sTD2DInputs[0], uv + ca).r;
	float lb = texture(sTD2DInputs[0], uv - ca).b;
	vec3 liquid = vec3(lr, lg.g, lb);

	// background: vertical gradient + soft backlight glow centred behind the figure
	vec3 bg = mix(uBgBot.rgb, uBgTop.rgb, smoothstep(0.0, 1.0, uv.y));
	float aspect = uTD2DInfos[0].res.z / uTD2DInfos[0].res.w;
	float glow = exp(-dot(dir * vec2(aspect, 1.3), dir * vec2(aspect, 1.3)) * 3.0);
	// idle: the backlight slowly breathes (≈6 s cycle) to draw people in
	float breath = 1.0 + uMisc.z * uMisc.w * (0.5 + 0.5 * sin(uMisc.y * 1.05));
	bg += uBgTop.rgb * glow * uBgBot.w * 4.0 * breath;

	vec3 col = bg * (1.0 - lg.a) + liquid;
	col += texture(sTD2DInputs[1], uv).rgb * uPost.y;

	col = aces(col * uPost.x);

	float vig = 1.0 - uPost.z * smoothstep(0.25, 0.95, length(dir * vec2(aspect * 0.8, 1.0)));
	col *= vig;

	float g = hash(uv * uTD2DInfos[0].res.zw + fract(uMisc.y * 13.17) * 100.0) - 0.5;
	col += g * uPost.w;

	col = pow(max(col, 0.0), vec3(1.0 / 1.1));               // gentle filmic lift
	fragColor = TDOutputSwizzle(vec4(col, 1.0));
}
