// Fit the landscape webcam image into the portrait output.
// in0: source (MediaPipe video or mask, landscape)
// Output resolution is set on the GLSL TOP (720x1280 portrait).
// - "cover" fit: fills the output, cropping the overflow (centre crop by default)
// - optional quarter-turn rotation for a camera physically mounted sideways
uniform vec4 uXf;   // x = quarter turns (0,1,2,3 = 0/90/180/270 deg), y = zoom, z = offset x, w = offset y

out vec4 fragColor;

void main()
{
	vec2 outRes = uTDOutputInfo.res.zw;
	vec2 srcRes = uTD2DInfos[0].res.zw;
	int turns = int(mod(floor(uXf.x + 0.5), 4.0));
	vec2 rotRes = (turns == 1 || turns == 3) ? srcRes.yx : srcRes;     // source size after rotation

	float aOut = outRes.x / outRes.y;
	float aRot = rotRes.x / rotRes.y;

	// output uv -> uv in the rotated source (cover fit)
	vec2 p = vUV.st - 0.5;
	vec2 q = (aRot > aOut) ? vec2(p.x * aOut / aRot, p.y) : vec2(p.x, p.y * aRot / aOut);
	q = q / max(uXf.y, 0.01) + uXf.zw;

	// undo the rotation: rotated-frame uv -> original source uv
	vec2 s;
	if (turns == 1)      s = vec2(-q.y,  q.x);
	else if (turns == 2) s = vec2(-q.x, -q.y);
	else if (turns == 3) s = vec2( q.y, -q.x);
	else                 s = q;
	s += 0.5;

	vec4 c = (any(lessThan(s, vec2(0.0))) || any(greaterThan(s, vec2(1.0)))) ? vec4(0.0) : texture(sTD2DInputs[0], s);
	fragColor = TDOutputSwizzle(c);
}
