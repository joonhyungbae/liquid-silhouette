// Liquid-chrome surface shading.
// in0: melt sim (premultiplied RGBA)
// in1: small blur of sim (gooey edge + fine ripples)
// in2: wide blur of sim (body volume / bulge)
// out: premultiplied HDR RGBA (alpha = liquid coverage). Background + post happen in grade.glsl.
// No webcam pixels reach this stage unless Photo Mix > 0.
uniform vec4 uEdge;    // x = alpha threshold, y = edge softness, z = normal strength, w = normal sample radius (px)
uniform vec4 uShape;   // x = volume (wide-blur bulge), y = surface ripple, z = iridescence, w = photo mix
uniform vec4 uEnv;     // x = reflection intensity, y = softbox sharpness, z = light rotation (rad), w = metalness (F0)
uniform vec4 uColA;    // rgb = liquid body colour (seen in thick, non-reflective parts)
uniform vec4 uColB;    // rgb = reflection tint

out vec4 fragColor;

float height(vec2 uv)
{
	vec4 s = texture(sTD2DInputs[1], uv);
	vec4 w = texture(sTD2DInputs[2], uv);
	float dye = dot(s.rgb, vec3(0.333));
	// sqrt profile makes the wide blur read as a rounded, thick liquid
	return s.a * 0.5 + sqrt(clamp(w.a, 0.0, 1.0)) * uShape.x + dye * uShape.y;
}

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

// procedural photo-studio environment (view space, y up, z toward viewer)
vec3 envMap(vec3 R)
{
	R.xz = rot(uEnv.z) * R.xz;
	float s = mix(0.25, 0.02, uEnv.y);                       // softbox edge width

	// floor -> wall -> ceiling gradient
	vec3 c = mix(vec3(0.010, 0.011, 0.014), vec3(0.09, 0.095, 0.11), smoothstep(-0.35, 0.25, R.y));
	c = mix(c, vec3(0.16, 0.17, 0.19), smoothstep(0.35, 0.95, R.y));

	// key: large overhead softbox
	float key = smoothstep(0.55 - s, 0.55 + s, dot(R, normalize(vec3(-0.35, 0.85, 0.40))));
	c += vec3(2.6) * key;

	// two tall strip lights, left and right
	float stripL = (1.0 - smoothstep(0.06, 0.06 + s, abs(R.x + 0.62))) * smoothstep(-0.3, 0.1, R.y) * step(0.0, R.z);
	float stripR = (1.0 - smoothstep(0.04, 0.04 + s, abs(R.x - 0.70))) * smoothstep(-0.2, 0.2, R.y) * step(0.0, R.z);
	c += vec3(1.6) * stripL + vec3(1.1, 1.15, 1.25) * stripR;

	// thin horizon line + faint warm bounce from below
	c += vec3(0.5) * exp(-abs(R.y - 0.02) * 40.0);
	c += vec3(0.05, 0.035, 0.02) * smoothstep(0.0, -0.8, R.y);
	return c;
}

vec3 iridescence(float x)
{
	return 0.5 + 0.5 * cos(6.2831853 * (vec3(0.0, 0.33, 0.67) + x));
}

void main()
{
	vec2 uv = vUV.st;
	vec2 t = uTD2DInfos[1].res.xy;

	vec4 sim = texture(sTD2DInputs[0], uv);
	vec4 soft = texture(sTD2DInputs[1], uv);

	float a = smoothstep(uEdge.x - uEdge.y, uEdge.x + uEdge.y, soft.a);
	if (a <= 0.0) { fragColor = TDOutputSwizzle(vec4(0.0)); return; }

	// wide Sobel gradient of the height field
	vec2 r = t * max(uEdge.w, 1.0);
	float h00 = height(uv + vec2(-r.x, -r.y)), h10 = height(uv + vec2(0.0, -r.y)), h20 = height(uv + vec2(r.x, -r.y));
	float h01 = height(uv + vec2(-r.x, 0.0)),                                     h21 = height(uv + vec2(r.x, 0.0));
	float h02 = height(uv + vec2(-r.x, r.y)),  h12 = height(uv + vec2(0.0, r.y)),  h22 = height(uv + vec2(r.x, r.y));
	float gx = (h20 + 2.0 * h21 + h22) - (h00 + 2.0 * h01 + h02);
	float gy = (h02 + 2.0 * h12 + h22) - (h00 + 2.0 * h10 + h20);
	// edges always curve away from the viewer (thin drips get rounded sides)
	float edgeCurve = (1.0 - a) * 2.0;
	vec3 N = normalize(vec3(-gx * uEdge.z * 0.125, -gy * uEdge.z * 0.125, 1.0 - edgeCurve * 0.5));

	vec3 V = vec3(0.0, 0.0, 1.0);
	vec3 R = reflect(-V, N);
	float NdV = clamp(N.z, 0.0, 1.0);

	// Schlick fresnel; metalness = F0
	float F = uEnv.w + (1.0 - uEnv.w) * pow(1.0 - NdV, 5.0);

	float dye = dot(soft.rgb / max(soft.a, 1e-4), vec3(0.333));
	vec3 tint = uColB.rgb * mix(vec3(1.0), iridescence((1.0 - NdV) * 1.6 + dye * 0.6), uShape.z * (0.35 + 0.65 * (1.0 - NdV)));
	vec3 refl = envMap(R) * tint * uEnv.x;

	// body: darker where the liquid is thick, lighter in thin drips
	float thick = clamp(texture(sTD2DInputs[2], uv).a, 0.0, 1.0);
	vec3 body = uColA.rgb * mix(1.4, 0.55, thick) * (0.92 + 0.16 * dye);

	// optional real image
	vec3 photo = sim.rgb / max(sim.a, 1e-4);
	body = mix(body, photo * 0.8, uShape.w);
	F = mix(F, F * 0.5, uShape.w);

	vec3 col = mix(body, refl, F);
	fragColor = TDOutputSwizzle(vec4(col * a, a));
}
