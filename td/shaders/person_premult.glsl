// Turn the person into a "liquid body" using only the MediaPipe mask.
// in0: webcam video   in1: selfie mask (white = person)
// out: premultiplied RGBA. RGB carries a procedural dye pattern (not the real
// face) so the flow is visible inside the body; uDye.z mixes the real photo back in.
uniform vec4 uMask; // x = mask low, y = mask high
uniform vec4 uDye;  // x = pattern scale, y = time, z = photo mix (0 = no real image), w = pattern contrast
uniform vec4 uCrop; // single-person crop: x = left u, y = right u, z = enable (0/1), w = edge softness (u)

out vec4 fragColor;

// Gradient noise with quintic fade: no visible lattice (value noise showed a grid).
vec2 grad(vec2 p)
{
	float a = fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123) * 6.2831853;
	return vec2(cos(a), sin(a));
}
float gnoise(vec2 p)
{
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(grad(i), f);
	float b = dot(grad(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(grad(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(grad(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.7071 + 0.5;
}
float fbm(vec2 p)
{
	// rotate each octave so lattice axes never line up
	const mat2 R = mat2(0.80, 0.60, -0.60, 0.80);
	float v = 0.0, amp = 0.55;
	for (int k = 0; k < 3; k++) { v += gnoise(p) * amp; p = R * p * 2.03; amp *= 0.45; }
	return v / 0.9;
}

void main()
{
	vec2 uv = vUV.st;
	float m = smoothstep(uMask.x, uMask.y, texture(sTD2DInputs[1], uv).r);

	// keep only the chosen person's column range (set by experience.py)
	float keep = smoothstep(uCrop.x - uCrop.w, uCrop.x, uv.x) * (1.0 - smoothstep(uCrop.y, uCrop.y + uCrop.w, uv.x));
	m *= mix(1.0, keep, uCrop.z);

	vec2 p = uv * vec2(uTD2DInfos[0].res.z / uTD2DInfos[0].res.w, 1.0) * uDye.x;
	float d = fbm(p + vec2(0.0, uDye.y * 0.15) + fbm(p * 0.5 - uDye.y * 0.05));
	d = clamp((d - 0.5) * uDye.w + 0.5, 0.0, 1.0);

	vec3 photo = texture(sTD2DInputs[0], uv).rgb;
	vec3 col = mix(vec3(d), photo, uDye.z);
	fragColor = TDOutputSwizzle(vec4(col * m, m));
}
