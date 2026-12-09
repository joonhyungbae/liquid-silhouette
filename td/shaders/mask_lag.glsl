// Temporal smoothing of the MediaPipe mask (removes edge flicker).
// in0: previous smoothed mask (Feedback TOP)   in1: current raw mask
uniform vec4 uLag; // x = smoothing (0 = raw, 0.9 = very smooth)

out vec4 fragColor;
void main()
{
	float prev = texture(sTD2DInputs[0], vUV.st).r;
	float cur = texture(sTD2DInputs[1], vUV.st).r;
	// follow faster when the mask grows than when it shrinks: limbs stay crisp
	float k = cur > prev ? uLag.x * 0.6 : uLag.x;
	float m = mix(cur, prev, k);
	fragColor = TDOutputSwizzle(vec4(m, m, m, 1.0));
}
