// Feedback melt simulation.
// in0: previous frame (Feedback TOP)   in1: current person (premultiplied RGBA)
// Each frame the previous image is pulled downward with a per-column speed
// (drip strands), smeared slightly (viscosity) and faded; the live person is
// deposited on top so the body keeps shedding liquid that drips away.
uniform float uTime;
uniform vec4 uFlow;    // x = fall speed (uv/frame), y = drip variation, z = wobble (px), w = strand freq
uniform vec4 uLife;    // x = decay per frame, y = deposit strength, z = viscosity smear (0..1), w = gravity bias toward bottom

out vec4 fragColor;

float hash(float n) { return fract(sin(n) * 43758.5453123); }
float noise1(float x)
{
	float i = floor(x);
	float f = fract(x);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);   // quintic: no kinks between strands
	return mix(hash(i), hash(i + 1.0), f);
}

void main()
{
	vec2 uv = vUV.st;
	vec2 texel = uTD2DInfos[0].res.xy;

	// per-column drip speed: slow large strands + fine strands
	float col = uv.x * uFlow.w;
	float n = noise1(col + uTime * 0.25) * 0.65 + noise1(col * 3.7 - uTime * 0.6) * 0.35;
	float strand = pow(n, 3.0) * 3.0;                    // a few fast strands, most slow
	float fall = uFlow.x * mix(1.0, strand, uFlow.y);
	fall *= 1.0 + uLife.w * (1.0 - uv.y);                // falls faster lower down (gravity feel)

	float wob = (noise1(uv.y * 25.0 + uTime * 1.3 + col) - 0.5) * uFlow.z;
	vec2 src = uv + vec2(wob * texel.x, fall);           // sample above -> content moves down

	vec4 prev = texture(sTD2DInputs[0], src);
	vec4 smear = texture(sTD2DInputs[0], src + vec2(0.0, texel.y * 3.0)) * 0.5
	           + texture(sTD2DInputs[0], src + vec2(texel.x, texel.y)) * 0.25
	           + texture(sTD2DInputs[0], src + vec2(-texel.x, texel.y)) * 0.25;
	prev = mix(prev, smear, uLife.z);
	prev *= uLife.x;

	vec4 cur = texture(sTD2DInputs[1], uv) * uLife.y;
	vec4 c = cur + prev * (1.0 - cur.a);                 // person "over" the dripping history
	fragColor = TDOutputSwizzle(c);
}
