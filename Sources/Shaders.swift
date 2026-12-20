import Foundation

enum FXShaders {
    static let source = #"""
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float2 resolution;
    float time;
    float duration;
    int mode;            // 0 = Gemini, 1 = Antigravity, 2 = Standalone Apple "hello, Dede"
    float dimStrength;   // 0.0 = pure transparent desktop, 0.28 = soft radial focus dim
    float scaleFactor;
    float heroShiftY;    // upward shift when hello, Dede is written beneath the icon
};

struct BrushUniforms {
    float2 resolution;
    float2 centerOffset; // normalized screen-height offset (y positive = downward)
    float2 penPos;       // normalized calligraphy-space live pen tip position
    float scale;         // calligraphy height in minDim units
    float writeProgress; // 0..1 stroke reveal progress
    float alpha;         // master fade-in / fade-out opacity
    float time;          // for flowing iridescent ink gradient & subtle sheen
    float passKind;      // 0 = shadow+glow aura pass, 1 = crisp glossy ink core pass
    float penActive;     // 0..1 live starlight pen nib intensity
};

struct FullscreenOut {
    float4 position [[position]];
    float2 uv;
};

vertex FullscreenOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 pos[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };
    FullscreenOut out;
    out.position = float4(pos[vid], 0.0, 1.0);
    out.uv = pos[vid] * 0.5 + 0.5;
    out.uv.y = 1.0 - out.uv.y;
    return out;
}

// MARK: - Math & Easing Helpers

inline float sat(float x) { return clamp(x, 0.0, 1.0); }
inline float2 sat(float2 x) { return clamp(x, float2(0.0), float2(1.0)); }
inline float3 sat(float3 x) { return clamp(x, float3(0.0), float3(1.0)); }

inline float easeOutCubic(float t) {
    float u = 1.0 - sat(t);
    return 1.0 - u * u * u;
}

inline float easeInCubic(float t) {
    float u = sat(t);
    return u * u * u;
}

inline float easeOutQuint(float t) {
    float u = 1.0 - sat(t);
    return 1.0 - u * u * u * u * u;
}

inline float easeInOutCubic(float t) {
    float u = sat(t);
    return u < 0.5 ? 4.0 * u * u * u : 1.0 - pow(-2.0 * u + 2.0, 3.0) * 0.5;
}

inline float springOut(float t, float freq, float damp) {
    float u = sat(t);
    if (u <= 0.0) return 0.0;
    if (u >= 1.0) return 1.0;
    return 1.0 - exp(-damp * u) * cos(freq * u);
}

inline float2 rot2(float2 p, float a) {
    float c = cos(a), s = sin(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

inline float sdSquircle(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

inline float sdSegment(float2 p, float2 a, float2 b) {
    float2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return length(pa - ba * h);
}

inline float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

inline float noise2D(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Top: Red, Left: Yellow, Bottom: Green, Right: Blue (exact Gemini orientation)
inline float3 geminiColorByDir(float2 dir) {
    float2 n = normalize(dir + float2(1e-5, 0.0));
    float wTop   = pow(sat(-n.y * 0.5 + 0.5), 1.6);
    float wBot   = pow(sat( n.y * 0.5 + 0.5), 1.6);
    float wLeft  = pow(sat(-n.x * 0.5 + 0.5), 1.6);
    float wRight = pow(sat( n.x * 0.5 + 0.5), 1.4) * 1.25;

    float3 cRed    = float3(1.00, 0.30, 0.29);
    float3 cYellow = float3(1.00, 0.78, 0.06);
    float3 cGreen  = float3(0.14, 0.78, 0.43);
    float3 cBlue   = float3(0.22, 0.55, 1.00);

    float wSum = max(wTop + wBot + wLeft + wRight, 1e-4);
    return (cRed * wTop + cGreen * wBot + cYellow * wLeft + cBlue * wRight) / wSum;
}

inline float3 antigravityColorByDir(float2 p) {
    float3 cRed   = float3(0.98, 0.35, 0.27);
    float3 cGold  = float3(0.98, 0.70, 0.12);
    float3 cGreen = float3(0.18, 0.76, 0.50);
    float3 cBlue  = float3(0.21, 0.54, 1.00);

    float topness = sat(-p.y * 2.2 + 0.35);
    float rightness = sat(p.x * 2.2 + 0.5);
    float3 topCol = mix(cGold, cRed, smoothstep(0.25, 0.78, rightness));
    float3 midCol = mix(cGreen, cBlue, smoothstep(0.18, 0.65, rightness));
    return mix(cBlue, mix(midCol, topCol, topness), smoothstep(0.32, -0.32, p.y));
}

// Smooth Apple-style iridescent Google 4-color gradient along cursive stroke u
inline float3 helloInkColor(float u, float t) {
    float phase = fract(u * 0.92 - t * 0.08 + 1.0);
    float3 c0 = float3(0.23, 0.57, 1.00); // Luminous Google Blue
    float3 c1 = float3(0.15, 0.80, 0.48); // Emerald Green
    float3 c2 = float3(1.00, 0.78, 0.10); // Radiant Gold
    float3 c3 = float3(1.00, 0.32, 0.30); // Coral Red
    float3 c4 = float3(0.55, 0.42, 1.00); // Soft Gemini Violet

    float x = phase * 5.0;
    int idx = int(floor(x));
    float f = smoothstep(0.0, 1.0, fract(x));
    if (idx == 0) return mix(c0, c1, f);
    if (idx == 1) return mix(c1, c2, f);
    if (idx == 2) return mix(c2, c3, f);
    if (idx == 3) return mix(c3, c4, f);
    return mix(c4, c0, f);
}

inline float4 overPremul(float4 dst, float4 src) {
    return src + dst * (1.0 - src.a);
}

inline float4 glowPremul(float3 color, float intensity, float opacityBias) {
    float lum = max(color.r, max(color.g, color.b)) * intensity;
    float a = sat(lum * opacityBias);
    float3 rgb = color * intensity;
    float maxRgb = max(rgb.r, max(rgb.g, rgb.b));
    if (maxRgb > 1.0) {
        rgb /= maxRgb;
        a = max(a, sat(opacityBias * 0.90));
    }
    return float4(rgb, a);
}

inline float uvBorderFade(float2 uv) {
    float2 edge = min(uv, 1.0 - uv);
    float d = min(edge.x, edge.y);
    return smoothstep(0.01, 0.08, d);
}

// MARK: - GEMINI LAUNCH EFFECT SHADER

fragment float4 geminiFragment(
    FullscreenOut in [[stage_in]],
    constant Uniforms& u [[buffer(0)]],
    texture2d<float> albedoTex [[texture(0)]],
    texture2d<float> sdfTex [[texture(1)]]
) {
    constexpr sampler linClamp(coord::normalized, address::clamp_to_edge, filter::linear);

    float t = u.time;
    float dur = u.duration;
    float minDim = min(u.resolution.x, u.resolution.y);
    float2 p = (in.uv - 0.5) * (u.resolution / minDim);
    // Smoothly lift hero slightly upward when "hello, Dede" writes beneath it!
    float liftP = easeInOutCubic((t - 0.62) / 0.55);
    p.y += 0.012 + u.heroShiftY * liftP;
    float r = length(p);

    float fadeOut = 1.0 - easeInCubic((t - (dur - 0.60)) / 0.60);
    float4 accum = float4(0.0);

    if (u.dimStrength > 0.001) {
        float2 pc = (in.uv - 0.5) * (u.resolution / minDim);
        float vig = exp(-dot(pc, pc) * 3.0) * u.dimStrength * smoothstep(0.0, 0.35, t) * fadeOut;
        accum = overPremul(accum, float4(0.015 * vig, 0.022 * vig, 0.045 * vig, vig));
    }

    // PHASE 1: Smooth 5-Segment Curved Spiral Comet Convergence (t = 0.00 -> 0.48s)
    float cometEnv = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.33, 0.49, t));
    if (cometEnv > 0.001) {
        float prog = easeInOutCubic(t / 0.40);
        float3 cometCols[4] = {
            float3(1.00, 0.30, 0.29),
            float3(1.00, 0.79, 0.08),
            float3(0.14, 0.80, 0.44),
            float3(0.24, 0.56, 1.00)
        };
        float baseAngles[4] = { -1.5707963, 3.1415926, 1.5707963, 0.0 };

        for (int i = 0; i < 4; i++) {
            float headP = prog;
            float tailP = max(0.0, prog - 0.38);
            float2 prevPt = float2(0.0);
            float trailAccum = 0.0;
            float2 headPos = float2(0.0);

            for (int s = 0; s <= 5; s++) {
                float frac = float(s) / 5.0;
                float sp = mix(headP, tailP, frac);
                float sr = mix(0.46, 0.0, sp);
                float ang = baseAngles[i] - (1.0 - sp) * 0.85;
                float2 pt = float2(cos(ang), sin(ang)) * sr;
                if (s == 0) {
                    headPos = pt;
                } else {
                    float dSeg = sdSegment(p, prevPt, pt);
                    float taper = 1.0 - frac * 0.82;
                    float width = mix(68.0, 145.0, frac);
                    trailAccum = max(trailAccum, (exp(-dSeg * width) * 0.88 + exp(-dSeg * 26.0) * 0.26) * taper);
                }
                prevPt = pt;
            }

            float dHead = length(p - headPos);
            float headGlow = exp(-dHead * 58.0) * 1.25 + exp(-dHead * 18.0) * 0.42;
            float3 col = mix(cometCols[i], float3(1.0, 0.98, 0.99), exp(-dHead * 95.0) * 0.65);
            accum = overPremul(accum, glowPremul(col, (trailAccum + headGlow) * cometEnv * 0.85, 0.72));
        }
    }

    // Singularity Convergence Flash
    float flashUp = smoothstep(0.27, 0.39, t);
    float flashDn = 1.0 - easeOutCubic((t - 0.39) / 0.36);
    float flashEnv = flashUp * flashDn;
    if (flashEnv > 0.001) {
        float coreFlash = exp(-r * 14.0) * 1.05 + exp(-r * 4.8) * 0.32;
        float3 flashCol = mix(geminiColorByDir(p), float3(0.95, 0.98, 1.0), exp(-r * 11.0) * 0.75);
        accum = overPremul(accum, glowPremul(flashCol, coreFlash * flashEnv * 0.88, 0.60));
    }

    // Ambient 4-Color Aurora Halo
    float haloIn = easeOutCubic((t - 0.34) / 0.45);
    float haloBreath = 1.0 + 0.045 * sin(t * 3.8);
    float haloEnv = haloIn * fadeOut;
    if (haloEnv > 0.001) {
        float2 pRot = rot2(p, -t * 0.16);
        float n1 = noise2D(pRot * 5.2 + float2(t * 0.4, -t * 0.3));
        float radialAura = exp(-r * r * (17.5 / haloBreath)) * (0.42 + 0.14 * n1);
        float3 auraCol = geminiColorByDir(rot2(p, 0.08 * sin(t * 2.1)));
        float softShadow = exp(-r * r * 38.0) * 0.15 * haloEnv;
        accum = overPremul(accum, float4(0.02 * softShadow, 0.03 * softShadow, 0.06 * softShadow, softShadow));
        accum = overPremul(accum, glowPremul(auraCol, radialAura * haloEnv * 0.80, 0.65));
    }

    // PHASE 2: Star-Shaped Chromatic Shockwave
    float waveT = (t - 0.35) / 0.90;
    if (waveT > 0.0 && waveT < 1.0) {
        float wp = easeOutQuint(waveT);
        float waveAlpha = (1.0 - easeOutCubic(waveT)) * smoothstep(0.0, 0.06, waveT);
        float2 q = abs(p);
        float rStar = pow(pow(max(q.x, 1e-5), 0.72) + pow(max(q.y, 1e-5), 0.72), 1.0 / 0.72);
        float targetR = mix(0.04, 0.44, wp);
        float thickness = mix(0.015, 0.004, wp);

        float ringR = exp(-pow((rStar - targetR * 1.016) / thickness, 2.0));
        float ringG = exp(-pow((rStar - targetR) / thickness, 2.0));
        float ringB = exp(-pow((rStar - targetR * 0.984) / thickness, 2.0));
        float3 dirCol = geminiColorByDir(p);
        float3 waveCol = dirCol * float3(ringR, ringG, ringB) * 1.12 + float3(0.35, 0.58, 1.0) * ringG * 0.25;
        float ringPeak = max(ringR, max(ringG, ringB));
        accum = overPremul(accum, glowPremul(waveCol, waveAlpha * 0.92, 0.76 * sat(ringPeak + 0.12)));
    }

    // 4-Axis Anamorphic Cross-Flare
    float flareIn = smoothstep(0.32, 0.44, t);
    float flareDecay = mix(1.0, 0.24, easeOutCubic((t - 0.45) / 0.65)) * fadeOut;
    float flareEnv = flareIn * flareDecay;
    if (flareEnv > 0.001) {
        float flareLen = mix(0.32, 0.22, easeOutCubic((t - 0.42) / 0.70));
        float horizBeam = exp(-abs(p.y) * 115.0) * exp(-abs(p.x) / flareLen);
        float vertBeam  = exp(-abs(p.x) * 115.0) * exp(-abs(p.y) / flareLen);
        float3 hCol = mix(float3(1.00, 0.78, 0.08), float3(0.24, 0.56, 1.00), smoothstep(-0.04, 0.04, p.x));
        float3 vCol = mix(float3(1.00, 0.31, 0.29), float3(0.15, 0.80, 0.45), smoothstep(-0.04, 0.04, p.y));
        float3 flareRgb = hCol * horizBeam + vCol * vertBeam + float3(0.95, 0.97, 1.0) * (horizBeam + vertBeam) * 0.28;
        accum = overPremul(accum, glowPremul(flareRgb, flareEnv * 0.78, 0.66));
    }

    // PHASE 3: Jewel-Like Liquid Glass Squircle Prism Halo
    float sqIn = easeOutCubic((t - 0.52) / 0.42);
    float sqOut = 1.0 - easeInCubic((t - (dur - 0.64)) / 0.58);
    float sqEnv = sqIn * sqOut;
    if (sqEnv > 0.001) {
        float sqSize = mix(0.146, 0.132, liftP * step(0.01, u.heroShiftY));
        float sqScale = mix(0.84, 1.0, easeOutCubic((t - 0.52) / 0.45)) * (1.0 + 0.04 * easeInCubic((t - (dur - 0.60)) / 0.60));
        float2 sp = p / sqScale;
        float dSq = sdSquircle(sp, float2(sqSize, sqSize), sqSize * 0.295);

        float insideSq = 1.0 - smoothstep(-0.002, 0.002, dSq);
        float glassRim = exp(-abs(dSq) * 340.0);
        float glassGlow = exp(-abs(dSq) * 52.0) * 0.28;

        float angle = atan2(sp.y, sp.x);
        float glint1 = pow(sat(cos(angle - t * 2.1 + 0.8)), 6.0);
        float glint2 = pow(sat(cos(angle - t * 2.1 + 3.94)), 8.0);
        float3 rimTint = mix(geminiColorByDir(sp), float3(1.0, 0.99, 1.0), 0.22 + 0.38 * (glint1 + glint2));

        float4 glassFill = float4(float3(0.95, 0.97, 1.0) * 0.08 * insideSq * sqEnv, 0.07 * insideSq * sqEnv);
        accum = overPremul(accum, glassFill);
        accum = overPremul(accum, glowPremul(rimTint, (glassRim * 0.88 + glassGlow) * sqEnv, 0.80));
    }

    // HERO: Exact Gemini 4-Color 3D-Beveled Sparkle Icon
    float heroT = (t - 0.34) / 0.58;
    float heroIn = smoothstep(0.32, 0.42, t);
    float exitProg = easeInCubic((t - (dur - 0.58)) / 0.58);
    float heroEnv = heroIn * (1.0 - exitProg);

    if (heroEnv > 0.001) {
        float sSpring = springOut(heroT, 9.2, 5.4);
        float twinkle = 1.0 + 0.065 * sin(sat((t - (dur - 0.72)) / 0.26) * 3.14159);
        float baseScale = mix(0.310, 0.278, liftP * step(0.01, u.heroShiftY));
        float iconScale = max(0.02, mix(0.09, baseScale, sSpring) * twinkle * (1.0 + 0.09 * exitProg));

        float rotAngle = mix(-0.74, 0.0, easeOutQuint(sat((t - 0.34) / 0.66))) + 0.20 * exitProg;
        float2 ip = rot2(p, rotAngle) / iconScale;
        float2 iconUV = ip + 0.5;

        if (iconUV.x > 0.0 && iconUV.x < 1.0 && iconUV.y > 0.0 && iconUV.y < 1.0) {
            float borderFade = uvBorderFade(iconUV);
            float4 sdfData = sdfTex.sample(linClamp, iconUV);
            float sdf = sdfData.r;
            float2 grad = normalize(sdfData.gb + float2(1e-5, 0.0));
            float3 albedo = albedoTex.sample(linClamp, iconUV).rgb;

            float edgeAura = exp(-max(sdf, 0.0) * 22.0) * 0.48 * borderFade;
            accum = overPremul(accum, glowPremul(albedo, edgeAura * heroEnv, 0.74));

            float aa = 1.35 / (minDim * iconScale);
            float bodyMask = 1.0 - smoothstep(-aa, aa, sdf);

            if (bodyMask > 0.001) {
                float depth = sat(-sdf / 0.052);
                float bevelRim = smoothstep(0.0, 0.92, 1.0 - depth);
                float3 n3 = normalize(float3(grad.x * bevelRim * 0.82, grad.y * bevelRim * 0.82, sqrt(max(0.10, 1.0 - bevelRim * 0.68))));
                float3 lightDir = normalize(float3(-0.48, -0.62, 0.62));
                float spec = pow(sat(dot(n3, lightDir)), 14.0) * 0.36;
                float rimFresnel = pow(bevelRim, 2.4) * 0.20;

                float sweepPos = mix(-0.75, 0.75, easeInOutCubic((t - 0.74) / 0.74));
                float sweepBand = exp(-pow((ip.x * 0.72 + ip.y * 0.68 - sweepPos) * 9.5, 2.0));
                float sweepEnv = smoothstep(0.72, 0.86, t) * (1.0 - smoothstep(1.36, 1.54, t));
                float endFlash = sin(sat((t - (dur - 0.72)) / 0.25) * 3.14159) * 0.28;

                float3 col = albedo * (1.03 + 0.08 * depth);
                col += float3(1.0, 0.99, 1.0) * (spec + rimFresnel * 0.6 + sweepBand * sweepEnv * 0.42 + endFlash * (0.35 + 0.65 * bevelRim));
                col = sat(col);

                float cov = bodyMask * heroEnv;
                accum = overPremul(accum, float4(col * cov, cov));
            }
        }
    }

    return float4(clamp(accum.rgb, 0.0, 1.0), sat(accum.a));
}

// MARK: - ANTIGRAVITY LAUNCH EFFECT SHADER

fragment float4 antigravityFragment(
    FullscreenOut in [[stage_in]],
    constant Uniforms& u [[buffer(0)]],
    texture2d<float> albedoTex [[texture(0)]],
    texture2d<float> sdfTex [[texture(1)]]
) {
    constexpr sampler linClamp(coord::normalized, address::clamp_to_edge, filter::linear);

    float t = u.time;
    float dur = u.duration;
    float minDim = min(u.resolution.x, u.resolution.y);
    float2 p = (in.uv - 0.5) * (u.resolution / minDim);
    float liftP = easeInOutCubic((t - 0.58) / 0.55);
    p.y += 0.010 + u.heroShiftY * liftP;
    float r = length(p);

    float fadeOut = 1.0 - easeInCubic((t - (dur - 0.66)) / 0.66);
    float4 accum = float4(0.0);

    if (u.dimStrength > 0.001) {
        float2 pc = (in.uv - 0.5) * (u.resolution / minDim);
        float vig = exp(-dot(pc, pc) * 2.9) * u.dimStrength * smoothstep(0.0, 0.35, t) * fadeOut;
        accum = overPremul(accum, float4(0.012 * vig, 0.022 * vig, 0.050 * vig, vig));
    }

    // PHASE 1: 3D Perspective Anti-Gravity Induction Ring
    float ringIn = easeOutCubic(t / 0.42);
    float ringOut = 1.0 - easeInCubic((t - (dur - 0.78)) / 0.58);
    float ringEnv = ringIn * ringOut;
    if (ringEnv > 0.001) {
        float ringY = mix(0.140, 0.122, liftP * step(0.01, u.heroShiftY));
        float2 rp = p - float2(0.0, ringY);
        float2 ep = float2(rp.x, rp.y * 3.4);
        float er = length(ep);
        float targetR = mix(0.03, 0.180, ringIn) * (1.0 + 0.025 * sin(t * 3.2));

        float mainRing = exp(-pow((er - targetR) / 0.0072, 2.0));
        float innerRing = exp(-pow((er - targetR * 0.64) / 0.0055, 2.0)) * 0.52;
        float ringGlow = exp(-pow((er - targetR) / 0.040, 2.0)) * 0.38;

        float ang = atan2(ep.y, ep.x);
        float pulse = 0.70 + 0.30 * sin(ang * 2.0 - t * 4.5);
        float3 ringCol = mix(
            float3(0.20, 0.56, 1.00),
            mix(float3(0.18, 0.82, 0.54), float3(1.00, 0.62, 0.18), 0.5 + 0.5 * cos(ang - t * 1.6)),
            0.35
        );
        float padGlow = exp(-er * er * 38.0) * 0.30;
        accum = overPremul(accum, glowPremul(ringCol, (mainRing * 1.08 * pulse + innerRing + ringGlow + padGlow) * ringEnv * 0.86, 0.74));

        for (int w = 0; w < 2; w++) {
            float wt = fract((t - 0.06) * 0.72 + float(w) * 0.5);
            float wAlpha = sin(wt * 3.14159) * smoothstep(0.06, 0.30, t) * ringOut * 0.42;
            float wy = ringY - wt * 0.23;
            float2 wp = p - float2(0.0, wy);
            float2 wep = float2(wp.x, wp.y * 3.4);
            float wr = length(wep);
            float wTarget = mix(0.172, 0.088, wt);
            float wLine = exp(-pow((wr - wTarget) / 0.0052, 2.0));
            accum = overPremul(accum, glowPremul(float3(0.28, 0.68, 1.0), wLine * wAlpha, 0.68));
        }
    }

    // PHASE 2 & 3: Upward Levitation Aurora Column
    float liftIn = easeOutCubic((t - 0.22) / 0.48);
    float liftEnv = liftIn * fadeOut;
    if (liftEnv > 0.001) {
        float colWidth = mix(0.100, 0.140, smoothstep(0.16, -0.22, p.y));
        float horizFade = exp(-pow(p.x / colWidth, 2.0));
        float vertFade = smoothstep(0.17, 0.06, p.y) * smoothstep(-0.34, -0.05, p.y);
        float n1 = noise2D(float2(p.x * 13.0, p.y * 6.5 + t * 2.6));
        float n2 = noise2D(float2(p.x * 22.0 - 1.7, p.y * 10.0 + t * 3.9));
        float ribbons = pow(sat(n1 * 0.65 + n2 * 0.45), 1.45);
        float3 auroraCol = mix(float3(0.18, 0.56, 1.00), antigravityColorByDir(p), 0.48);
        float beamIntensity = horizFade * vertFade * (0.24 + 0.48 * ribbons) * liftEnv;
        accum = overPremul(accum, glowPremul(auroraCol, beamIntensity * 0.78, 0.62));
    }

    // HERO: Levitating Antigravity 'A'
    float heroAppear = smoothstep(0.18, 0.30, t);
    float exitProg = easeInCubic((t - (dur - 0.80)) / 0.76);
    float heroEnv = heroAppear * (1.0 - exitProg);

    if (heroEnv > 0.001) {
        float riseSpring = springOut((t - 0.18) / 0.78, 7.4, 5.3);
        float hover = sin((t - 0.75) * 4.4) * 0.0075 * smoothstep(0.55, 1.05, t) * (1.0 - exitProg);
        float ascent = -0.26 * exitProg * exitProg;
        float yOffset = mix(0.145, -0.008, riseSpring) + hover + ascent;

        float targetScale = mix(0.340, 0.305, liftP * step(0.01, u.heroShiftY));
        float iconScale = mix(0.245, targetScale, easeOutCubic((t - 0.18) / 0.52)) * (1.0 + 0.05 * exitProg);
        float2 ip = (p - float2(0.0, yOffset)) / iconScale;
        float2 iconUV = ip + 0.5;

        if (iconUV.x > 0.0 && iconUV.x < 1.0 && iconUV.y > 0.0 && iconUV.y < 1.0) {
            float borderFade = uvBorderFade(iconUV);
            float4 sdfData = sdfTex.sample(linClamp, iconUV);
            float sdf = sdfData.r;
            float2 grad = normalize(sdfData.gb + float2(1e-5, 0.0));
            float3 albedo = albedoTex.sample(linClamp, iconUV).rgb;

            float shadowMask = exp(-max(sdf, 0.0) * 18.0) * smoothstep(0.42, 0.82, t) * (1.0 - exitProg) * 0.16 * borderFade;
            accum = overPremul(accum, float4(0.015 * shadowMask, 0.025 * shadowMask, 0.06 * shadowMask, shadowMask));

            float echoT = (t - 0.56) / 0.86;
            if (echoT > 0.0 && echoT < 1.0) {
                float ep = easeOutQuint(echoT);
                float eAlpha = (1.0 - easeOutCubic(echoT)) * smoothstep(0.0, 0.08, echoT) * borderFade;
                float targetD = mix(0.0, 0.175, ep);
                float wEcho = exp(-pow((sdf - targetD) / mix(0.013, 0.0045, ep), 2.0));
                accum = overPremul(accum, glowPremul(albedo * 1.12 + float3(0.12, 0.22, 0.35), wEcho * eAlpha * 0.90, 0.76));
            }

            float outerAura = exp(-max(sdf, 0.0) * 20.0) * 0.48 * heroEnv * borderFade;
            accum = overPremul(accum, glowPremul(albedo, outerAura, 0.72));

            float traceHead = mix(0.38, -0.38, easeOutCubic((t - 0.18) / 0.50));
            float traceMask = smoothstep(traceHead - 0.10, traceHead + 0.07, ip.y);
            float contourLine = exp(-pow(sdf / 0.009, 2.0));
            float traceIntensity = (1.0 - smoothstep(0.60, 1.08, t)) * 1.05 + 0.20;
            float3 contourCol = mix(albedo * 1.18, float3(0.90, 0.96, 1.0), 0.32);
            accum = overPremul(accum, glowPremul(contourCol, contourLine * traceMask * traceIntensity * heroEnv * borderFade, 0.80));

            if (exitProg > 0.02) {
                float2 trailUV = (p - float2(0.0, yOffset + 0.055 * exitProg)) / iconScale + 0.5;
                if (trailUV.x > 0.02 && trailUV.x < 0.98 && trailUV.y > 0.02 && trailUV.y < 0.98) {
                    float tSdf = sdfTex.sample(linClamp, trailUV).r;
                    float tMask = (1.0 - smoothstep(-0.008, 0.022, tSdf)) * exitProg * (1.0 - exitProg) * 0.58;
                    accum = overPremul(accum, glowPremul(albedo, tMask, 0.58));
                }
            }

            float fillFront = mix(0.40, -0.40, easeOutCubic((t - 0.34) / 0.46));
            float fillReveal = smoothstep(fillFront - 0.14, fillFront + 0.08, ip.y);
            float aa = 1.35 / (minDim * iconScale);
            float bodyMask = (1.0 - smoothstep(-aa, aa, sdf)) * fillReveal;

            if (bodyMask > 0.001) {
                float depth = sat(-sdf / 0.044);
                float bevel = smoothstep(0.0, 0.95, 1.0 - depth);
                float3 n3 = normalize(float3(grad.x * bevel * 0.78, grad.y * bevel * 0.78, sqrt(max(0.12, 1.0 - bevel * 0.62))));
                float3 lDir = normalize(float3(-0.35, -0.72, 0.60));
                float spec = pow(sat(dot(n3, lDir)), 14.0) * 0.30;

                float sheenY = mix(0.36, -0.36, easeInOutCubic((t - 0.86) / 0.68));
                float sheenBand = exp(-pow((ip.y - sheenY) * 10.5, 2.0));
                float sheenEnv = smoothstep(0.84, 0.96, t) * (1.0 - smoothstep(1.42, 1.60, t));
                float archUnderLight = sat(grad.y * 0.85 + 0.15) * bevel * smoothstep(-0.02, 0.14, ip.y) * 0.26;

                float3 col = albedo * (1.02 + 0.07 * depth);
                col += float3(0.68, 0.86, 1.0) * archUnderLight;
                col += float3(1.0, 0.99, 1.0) * (spec + bevel * 0.12 + sheenBand * sheenEnv * 0.28);
                col = sat(col);

                float cov = bodyMask * heroEnv;
                accum = overPremul(accum, float4(col * cov, cov));
            }
        }
    }

    return float4(clamp(accum.rgb, 0.0, 1.0), sat(accum.a));
}

// MARK: - STANDALONE APPLE "hello, Dede" AMBIENT AURORA BACKDROP

fragment float4 helloBackdropFragment(
    FullscreenOut in [[stage_in]],
    constant Uniforms& u [[buffer(0)]]
) {
    float t = u.time;
    float dur = u.duration;
    float minDim = min(u.resolution.x, u.resolution.y);
    float2 p = (in.uv - 0.5) * (u.resolution / minDim);

    float env = smoothstep(0.0, 0.45, t) * (1.0 - easeInCubic((t - (dur - 0.68)) / 0.68));
    float4 accum = float4(0.0);

    if (u.dimStrength > 0.001) {
        float vig = exp(-(p.x * p.x * 1.4 + p.y * p.y * 4.5)) * u.dimStrength * env;
        accum = overPremul(accum, float4(0.015 * vig, 0.020 * vig, 0.042 * vig, vig));
    }

    // Soft horizontal iridescent Apple aura pillow floating behind the cursive script
    float pillow = exp(-(p.x * p.x * 2.8 + p.y * p.y * 16.0));
    float n1 = noise2D(p * 3.8 + float2(-t * 0.35, t * 0.15));
    float3 col = helloInkColor(sat(p.x * 0.85 + 0.5), t * 1.2);
    accum = overPremul(accum, glowPremul(col, pillow * (0.24 + 0.10 * n1) * env, 0.48));

    return float4(clamp(accum.rgb, 0.0, 1.0), sat(accum.a));
}

// MARK: - APPLE-STYLE CURSIVE CALLIGRAPHY RIBBON SHADER ("hello, Dede")

struct BrushVertexIn {
    float2 position;
    float2 normal;
    float progress;
    float halfWidth;
    float side;
    float strokeIndex;
};

struct BrushVertOut {
    float4 position [[position]];
    float progress;
    float side;       // [-1, 1] across expanded quad
    float halfWidth;
    float strokeIndex;
};

vertex BrushVertOut brushVertex(
    uint vid [[vertex_id]],
    constant BrushVertexIn* verts [[buffer(0)]],
    constant BrushUniforms& b [[buffer(1)]]
) {
    BrushVertexIn v = verts[vid];
    float minDim = min(b.resolution.x, b.resolution.y);
    float2 aspect = minDim / b.resolution;

    // Pass 0 expands ribbon 2.75x for soft drop shadow + chromatic aura halo;
    // Pass 1 expands ribbon 1.18x for crisp AA solid glossy ink core!
    float widthMult = (b.passKind < 0.5) ? 2.75 : 1.18;
    float2 localPos = v.position + v.normal * (v.side * v.halfWidth * widthMult);
    // Subtle downward shadow offset on glow/shadow pass
    if (b.passKind < 0.5) {
        localPos.y += 0.012;
    }

    float2 screenPos = b.centerOffset + localPos * b.scale;
    float2 clipPos = screenPos * aspect * 2.0;
    clipPos.y = -clipPos.y;

    BrushVertOut out;
    out.position = float4(clipPos, 0.0, 1.0);
    out.progress = v.progress;
    out.side = v.side;
    out.halfWidth = v.halfWidth;
    out.strokeIndex = v.strokeIndex;
    return out;
}

fragment float4 brushFragment(
    BrushVertOut in [[stage_in]],
    constant BrushUniforms& b [[buffer(1)]]
) {
    if (b.alpha <= 0.002) discard_fragment();

    // Smooth real-time writing reveal with organic rounded wet-ink nib taper at writeProgress!
    float distBehindTip = b.writeProgress - in.progress;
    if (distBehindTip < -0.003) discard_fragment();
    float tipReveal = smoothstep(-0.002, 0.008, distBehindTip);

    // Subtle tip roundness when right at the moving nib
    float tipPinch = mix(0.45, 1.0, smoothstep(0.0, 0.010, distBehindTip));
    float d = abs(in.side) / max(tipPinch, 0.25);

    float3 inkCol = helloInkColor(in.progress, b.time);

    if (b.passKind < 0.5) {
        // PASS 0: Subtle dark ambient drop shadow (for light-wallpaper legibility!) + silky 4-color outer glow!
        float shadow = exp(-d * d * 4.2) * 0.24 * tipReveal * b.alpha;
        float glow   = exp(-d * d * 2.4) * 0.42 * tipReveal * b.alpha;
        float4 dst = float4(0.02 * shadow, 0.03 * shadow, 0.07 * shadow, shadow);
        float4 src = glowPremul(inkCol, glow, 0.62);
        float4 res = overPremul(dst, src);
        return float4(clamp(res.rgb, 0.0, 1.0), sat(res.a));
    } else {
        // PASS 1: Crisp 3D Liquid-Glass Glossy Apple Calligraphy Ink Core!
        // Core edge sits at d = 1.0 / 1.18 = 0.847; anti-alias cleanly over ~1.5 screen pixels via fwidth!
        float aa = max(fwidth(d), 0.035);
        float coreEdge = 0.847;
        float mask = 1.0 - smoothstep(coreEdge - aa, coreEdge + aa, d);
        if (mask <= 0.002) discard_fragment();

        // Velvety solid Apple Liquid Calligraphy finish (broad gentle highlight, never a hollow white stripe!)
        float softDome = sqrt(max(0.0, 1.0 - (d / coreEdge) * (d / coreEdge)));
        float upperHighlight = smoothstep(-0.65, 0.55, -in.side) * softDome * 0.14;
        float postT = sat((b.writeProgress - 0.999) * 100.0);
        float glintPos = fract(b.time * 0.52);
        float glint = exp(-pow((in.progress - glintPos) * 10.0, 2.0)) * 0.22 * postT;
        float freshTip = exp(-max(distBehindTip, 0.0) * 44.0) * 0.38 * b.penActive;

        float3 brightTint = min(inkCol * 1.22 + float3(0.16), float3(1.0));
        float3 col = mix(inkCol, brightTint, sat(upperHighlight + glint + freshTip));
        col += float3(1.0, 0.99, 1.0) * (freshTip * 0.28 + glint * 0.16);
        col = sat(col);

        float cov = mask * tipReveal * b.alpha;
        return float4(col * cov, cov);
    }
}

// MARK: - LIVE STARLIGHT PEN NIB (✦) RIDING THE CALLIGRAPHY BRUSH TIP

struct NibVertOut {
    float4 position [[position]];
    float2 localUV;
    float3 color;
    float alpha;
};

vertex NibVertOut penNibVertex(
    uint vid [[vertex_id]],
    constant BrushUniforms& b [[buffer(0)]]
) {
    float2 quad[6] = {
        float2(-1, -1), float2( 1, -1), float2(-1,  1),
        float2( 1, -1), float2( 1,  1), float2(-1,  1)
    };
    float2 q = quad[vid];
    float minDim = min(b.resolution.x, b.resolution.y);
    float2 aspect = minDim / b.resolution;

    float nibSize = b.scale * 0.24;
    float2 screenPos = b.centerOffset + b.penPos * b.scale + q * nibSize;
    float2 clipPos = screenPos * aspect * 2.0;
    clipPos.y = -clipPos.y;

    NibVertOut out;
    out.position = float4(clipPos, 0.0, 1.0);
    out.localUV = q;
    out.color = helloInkColor(b.writeProgress, b.time);
    out.alpha = b.penActive * b.alpha;
    return out;
}

fragment float4 penNibFragment(NibVertOut in [[stage_in]]) {
    if (in.alpha <= 0.002) discard_fragment();
    float2 p = in.localUV;
    float d = length(p);
    float2 q = abs(p);

    // Radiant 4-point Gemini sparkle pen nib!
    float star = pow(pow(max(q.x, 1e-4), 0.56) + pow(max(q.y, 1e-4), 0.56), 1.0 / 0.56);
    float crisp = 1.0 - smoothstep(0.45, 0.72, star);
    float rays = (exp(-q.x * 13.0 - q.y * 2.8) + exp(-q.y * 13.0 - q.x * 2.8)) * 0.85;
    float halo = exp(-d * d * 5.2) * 0.58;
    float core = exp(-d * d * 24.0);

    float shape = sat(crisp + rays + halo);
    float3 rgb = mix(in.color, float3(1.0, 0.99, 1.0), sat(core * 0.82 + crisp * 0.25));
    float a = sat(shape * in.alpha);
    return float4(rgb * a, a);
}

// MARK: - GPU INSTANCED PARTICLE PASS

struct ParticleData {
    float2 origin;
    float2 velocity;
    float4 color;  // rgb + kind (0 = 4-pt sparkle, 1 = solid bokeh orb, 2 = upward streak)
    float4 timing; // x = delay, y = lifetime, z = size, w = seed/phase
};

struct ParticleVertOut {
    float4 position [[position]];
    float2 localUV;
    float4 color;
    float alpha;
    float kind;
    float phase;
};

vertex ParticleVertOut particleVertex(
    uint vid [[vertex_id]],
    uint iid [[instance_id]],
    constant Uniforms& u [[buffer(0)]],
    constant ParticleData* particles [[buffer(1)]]
) {
    float2 quad[6] = {
        float2(-1, -1), float2( 1, -1), float2(-1,  1),
        float2( 1, -1), float2( 1,  1), float2(-1,  1)
    };
    float2 q = quad[vid];
    ParticleData p = particles[iid];

    float lt = u.time - p.timing.x;
    float life = sat(lt / max(p.timing.y, 0.01));
    float masterOut = 1.0 - easeInCubic((u.time - (u.duration - 0.58)) / 0.58);

    ParticleVertOut out;
    out.localUV = q;
    out.color = float4(p.color.rgb, 1.0);
    out.kind = p.color.a;
    out.phase = p.timing.w;

    if (lt <= 0.0 || life >= 1.0) {
        out.position = float4(2.0, 2.0, 0.0, 1.0);
        out.alpha = 0.0;
        return out;
    }

    float minDim = min(u.resolution.x, u.resolution.y);
    float2 aspect = minDim / u.resolution;
    float liftP = easeInOutCubic((u.time - 0.60) / 0.55);

    float2 pos;
    float size = p.timing.z;
    float alpha;

    if (u.mode == 0) {
        float easeP = 1.0 - pow(1.0 - life, 2.6);
        pos = p.origin + p.velocity * easeP;
        pos = rot2(pos, life * 0.24 * (p.timing.w > 0.5 ? 1.0 : -1.0));
        pos.y -= 0.012 + u.heroShiftY * liftP;
        float twinkle = 0.58 + 0.42 * sin(u.time * (7.5 + p.timing.w * 6.0) + p.timing.w * 19.0);
        alpha = smoothstep(0.0, 0.14, life) * (1.0 - easeInCubic((life - 0.55) / 0.45)) * twinkle * masterOut;
        size *= (0.65 + 0.55 * sin(life * 3.14159));
    } else if (u.mode == 1) {
        float rise = lt * 0.42 + lt * lt * 0.26;
        float sway = sin(u.time * (2.2 + p.timing.w * 1.8) + p.timing.w * 25.0) * 0.018 * (0.4 + life);
        pos = p.origin + float2(p.velocity.x * life * 0.55 + sway, -rise * abs(p.velocity.y));
        pos.y -= 0.010 + u.heroShiftY * liftP;
        alpha = smoothstep(0.0, 0.18, life) * (1.0 - easeInCubic((life - 0.58) / 0.42)) * masterOut;
        if (p.color.a > 1.5) {
            q.y *= 3.2;
            q.x *= 0.42;
        }
    } else {
        // Standalone Apple "hello, Dede": delicate ink-trail sparkles drifting softly off the handwriting!
        float easeP = 1.0 - pow(1.0 - life, 2.0);
        pos = p.origin + p.velocity * easeP + float2(0.0, -life * 0.045);
        float twinkle = 0.55 + 0.45 * sin(u.time * (8.5 + p.timing.w * 5.0) + p.timing.w * 17.0);
        alpha = smoothstep(0.0, 0.12, life) * (1.0 - easeInCubic((life - 0.45) / 0.55)) * twinkle * masterOut;
        size *= (0.55 + 0.60 * sin(life * 3.14159));
    }

    float2 clipPos = (pos + q * size) * aspect * 2.0;
    clipPos.y = -clipPos.y;
    out.position = float4(clipPos, 0.0, 1.0);
    out.alpha = alpha;
    return out;
}

fragment float4 particleFragment(ParticleVertOut in [[stage_in]]) {
    if (in.alpha <= 0.002) discard_fragment();

    float2 p = in.localUV;
    float d = length(p);
    float shape = 0.0;
    float core = 0.0;

    if (in.kind < 0.5) {
        float2 q = abs(p);
        float star = pow(pow(max(q.x, 1e-4), 0.58) + pow(max(q.y, 1e-4), 0.58), 1.0 / 0.58);
        float crisp = 1.0 - smoothstep(0.60, 0.82, star);
        float crossRays = (exp(-q.x * 11.0 - q.y * 2.8) + exp(-q.y * 11.0 - q.x * 2.8)) * 0.62;
        float halo = exp(-d * d * 5.0) * 0.40;
        shape = sat(crisp * 0.95 + crossRays + halo);
        core = exp(-d * d * 24.0) * 0.48;
    } else if (in.kind < 1.5) {
        float disc = 1.0 - smoothstep(0.28, 0.72, d);
        float soft = exp(-d * d * 4.2) * 0.62;
        shape = sat(disc * 0.85 + soft);
        core = exp(-d * d * 16.0) * 0.42;
    } else {
        float streak = exp(-p.x * p.x * 8.5) * exp(-p.y * p.y * 2.4);
        shape = streak;
        core = exp(-p.x * p.x * 24.0) * exp(-p.y * p.y * 7.0) * 0.45;
    }

    float3 brightTint = min(in.color.rgb * 1.38 + float3(0.14), float3(1.0));
    float3 rgb = mix(in.color.rgb, brightTint, core);
    float a = sat(shape * in.alpha * 0.96);
    return float4(rgb * a, a);
}
"""#
}
