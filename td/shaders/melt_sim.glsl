// Feedback melt simulation.
// in0: previous frame (Feedback TOP)   in1: current person (premultiplied RGBA)
// Each frame the previous image is pulled downward with a per-column speed
// (drip strands), smeared slightly (viscosity) and faded; the live person is
// deposited on top so the body keeps shedding liquid that drips away.
uniform float uTime;
uniform vec4 uFlow;    // x = fall speed (uv/frame), y = drip variation, z = wobble (px), w = strand freq
uniform vec4 uLife;    // x = decay per frame, y = deposit strength, z = viscosity smear (0..1), w = gravity bias toward bottom
uniform vec4 uIdle;    // x = idle amount (0..1, from experience.py), y = drip density (0..1), z = drip lanes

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
	// idle: each drip lane runs at its own steady speed so drops travel the full height
	float idleLane = floor(uv.x * max(uIdle.z, 1.0));
	fall = mix(fall, uFlow.x * (1.4 + 1.6 * hash(idleLane * 5.37)) * (1.0 + uLife.w * (1.0 - uv.y)), uIdle.x);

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

	// idle: when nobody is there, occasional drops seep in from the top edge and run down,
	// so the screen stays alive and invites people closer
	if (uIdle.x > 0.0 && uv.y > 0.975)
	{
		float lanes = max(uIdle.z, 1.0);
		float lane = floor(uv.x * lanes);
		float inLane = 1.0 - smoothstep(0.15, 0.35, abs(fract(uv.x * lanes) - 0.5));
		float rate = 0.12 + hash(lane * 7.13) * 0.25;                      // drops per second for this lane
		float cycle = floor(uTime * rate + hash(lane));
		float laneOn = step(1.0 - uIdle.y, hash(lane * 3.1 + cycle * 17.7)); // only some lanes drip each cycle
		float pulse = 1.0 - smoothstep(0.0, 0.06, fract(uTime * rate + hash(lane)));
		float e = inLane * laneOn * pulse * uIdle.x;
		c = mix(c, vec4(vec3(0.5), 1.0), e * 0.9);
	}
	fragColor = TDOutputSwizzle(c);
}
