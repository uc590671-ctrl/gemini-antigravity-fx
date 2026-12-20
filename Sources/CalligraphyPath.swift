import Foundation
import Metal
import simd

struct BrushVertex {
    var position: SIMD2<Float>   // normalized calligraphy space (centered around 0, height ~1.0)
    var normal: SIMD2<Float>     // unit perpendicular normal to stroke direction
    var progress: Float          // arc-length progress u in [0, 1]
    var halfWidth: Float         // calligraphic half-width (thicker on downstrokes, slender on upstrokes)
    var side: Float              // -1.0 or +1.0 across ribbon
    var strokeIndex: Float       // which stroke (0..5)
}

struct CalligraphySample {
    var pos: SIMD2<Float>
    var progress: Float
    var tangent: SIMD2<Float>
}

/// Generates Apple-style centripetal Catmull-Rom cursive centerline geometry for "hello, Dede"
/// as a silky, GPU-ready variable-width Metal triangle-strip ribbon + arc-length pen-tip tracker.
final class HelloCalligraphyGeometry {
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int
    let samples: [CalligraphySample]
    let boundsWidth: Float
    let boundsHeight: Float

    init(device: MTLDevice) {
        // Handcrafted & visually verified Apple-style cursive strokes for "hello, Dede"
        // Baseline y = 0.0, x-height = 1.0, ascender = 2.24, descender = -0.40
        let rawStrokes: [[SIMD2<Float>]] = [
            // Stroke 0a: tall airy loop & downstem of "h" (split at natural bottom reversal to avoid hairpin normal twist!)
            [
                SIMD2(-0.04, 0.72), SIMD2(0.38, 1.06), SIMD2(0.84, 1.72),
                SIMD2(1.04, 2.16),  SIMD2(0.85, 2.26), SIMD2(0.60, 1.98),
                SIMD2(0.44, 1.32),  SIMD2(0.28, 0.44), SIMD2(0.22, 0.02)
            ],
            // Stroke 0b: seamless arch of "h" -> "ell" (0-gap continuous continuation from bottom of h stem!)
            [
                SIMD2(0.24, 0.08),
                SIMD2(0.44, 0.58),  SIMD2(0.76, 1.00), SIMD2(1.06, 1.02),
                SIMD2(1.16, 0.74),  SIMD2(1.08, 0.26), SIMD2(1.18, 0.04),
                // e
                SIMD2(1.50, 0.14),  SIMD2(1.86, 0.44), SIMD2(2.04, 0.80),
                SIMD2(1.94, 1.03),  SIMD2(1.70, 0.96), SIMD2(1.52, 0.62),
                SIMD2(1.52, 0.20),  SIMD2(1.74, 0.03), SIMD2(2.12, 0.14),
                // first tall l
                SIMD2(2.50, 0.68),  SIMD2(2.94, 1.56), SIMD2(3.14, 2.14),
                SIMD2(2.94, 2.24),  SIMD2(2.70, 1.94), SIMD2(2.52, 1.22),
                SIMD2(2.42, 0.44),  SIMD2(2.50, 0.04), SIMD2(2.84, 0.14),
                // second tall l
                SIMD2(3.22, 0.68),  SIMD2(3.66, 1.56), SIMD2(3.86, 2.14),
                SIMD2(3.66, 2.24),  SIMD2(3.42, 1.94), SIMD2(3.24, 1.22),
                SIMD2(3.14, 0.44),  SIMD2(3.22, 0.04),
                // low connector toward o
                SIMD2(3.56, 0.12),  SIMD2(3.76, 0.34)
            ],
            // Stroke 1: open counter-clockwise "o" + Apple signature top exit flick
            [
                SIMD2(4.36, 0.92),  SIMD2(4.14, 1.05), SIMD2(3.86, 0.92),
                SIMD2(3.70, 0.54),  SIMD2(3.74, 0.16), SIMD2(4.02, 0.02),
                SIMD2(4.34, 0.18),  SIMD2(4.48, 0.56), SIMD2(4.36, 0.92),
                SIMD2(4.24, 0.80),  SIMD2(4.46, 0.72), SIMD2(4.80, 0.88)
            ],
            // Stroke 2: sleek calligraphic comma ","
            [
                SIMD2(4.96, 0.14),  SIMD2(4.99, -0.05), SIMD2(4.88, -0.26),
                SIMD2(4.72, -0.40)
            ],
            // Stroke 3: iconic sweeping Capital Cursive "D"
            [
                SIMD2(6.24, 2.02),  SIMD2(6.08, 1.38), SIMD2(5.90, 0.68),
                SIMD2(5.74, 0.14),  SIMD2(5.58, -0.02), SIMD2(5.48, 0.12),
                SIMD2(5.68, 0.22),  SIMD2(6.18, 0.04), SIMD2(6.76, 0.14),
                SIMD2(7.20, 0.56),  SIMD2(7.36, 1.18), SIMD2(7.24, 1.78),
                SIMD2(6.84, 2.16),  SIMD2(6.28, 2.22), SIMD2(5.84, 2.02),
                SIMD2(5.74, 1.74),  SIMD2(5.98, 1.58)
            ],
            // Stroke 4: open "e" after D
            [
                SIMD2(7.52, 0.30),  SIMD2(7.86, 0.52), SIMD2(8.06, 0.84),
                SIMD2(7.96, 1.03),  SIMD2(7.72, 0.96), SIMD2(7.56, 0.62),
                SIMD2(7.56, 0.20),  SIMD2(7.78, 0.03), SIMD2(8.14, 0.14),
                SIMD2(8.32, 0.34)
            ],
            // Stroke 5: crisp open-bowl "d" + final flowing "e" with joyful upward Apple flourish
            [
                SIMD2(8.94, 0.88),  SIMD2(8.72, 1.04), SIMD2(8.42, 0.92),
                SIMD2(8.26, 0.54),  SIMD2(8.30, 0.16), SIMD2(8.56, 0.03),
                SIMD2(8.82, 0.20),  SIMD2(8.96, 0.62), SIMD2(9.16, 1.38),
                SIMD2(9.36, 2.06),  SIMD2(9.40, 2.24), SIMD2(9.24, 2.22),
                SIMD2(9.10, 1.88),  SIMD2(8.98, 1.18), SIMD2(8.88, 0.44),
                SIMD2(8.94, 0.04),
                // final e + flourish
                SIMD2(9.28, 0.14),  SIMD2(9.64, 0.44), SIMD2(9.84, 0.80),
                SIMD2(9.74, 1.03),  SIMD2(9.50, 0.96), SIMD2(9.32, 0.62),
                SIMD2(9.32, 0.20),  SIMD2(9.54, 0.03), SIMD2(9.96, 0.14),
                SIMD2(10.32, 0.46), SIMD2(10.60, 0.76)
            ]
        ]

        // Evaluate smooth centripetal Catmull-Rom curves
        let curves = rawStrokes.map { Self.catmullRomChain($0, samplesPerSeg: 18) }

        // Compute bounding box to normalize cleanly around (0, 0) with height = 1.0 (in top-down screen y!)
        var minX: Float = .greatestFiniteMagnitude
        var maxX: Float = -.greatestFiniteMagnitude
        var minY: Float = .greatestFiniteMagnitude
        var maxY: Float = -.greatestFiniteMagnitude
        for c in curves {
            for p in c {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minY = min(minY, p.y); maxY = max(maxY, p.y)
            }
        }
        let cx = (minX + maxX) * 0.5
        let cy = (minY + maxY) * 0.5
        let normScale = 1.0 / max(maxY - minY, 0.001)
        self.boundsWidth = (maxX - minX) * normScale
        self.boundsHeight = 1.0

        // Compute total arc length (plus brief natural pen-lift rhythm gaps between strokes)
        var strokeLens: [Float] = []
        var totalLen: Float = 0
        let liftGap: Float = 0.28 // subtle pause when lifting pen for comma / capital D / bowls
        for (si, c) in curves.enumerated() {
            var l: Float = 0
            for i in 0..<(c.count - 1) {
                l += simd_length(c[i + 1] - c[i])
            }
            strokeLens.append(l)
            totalLen += l
            if si < curves.count - 1 {
                // Zero gap at si == 0 (h stem -> h arch continuous retrace!); gentle pen-lift pause at comma & D
                if si == 0 {
                    totalLen += 0.0
                } else {
                    totalLen += (si == 2 || si == 3) ? liftGap * 1.5 : liftGap * 0.60
                }
            }
        }

        // Build GPU vertex & index buffers + lookup samples for real-time pen nib tracking
        var vertices: [BrushVertex] = []
        var indices: [UInt32] = []
        var allSamples: [CalligraphySample] = []

        var accLen: Float = 0
        for (si, c) in curves.enumerated() {
            guard c.count >= 2 else { continue }
            let baseVertOffset = UInt32(vertices.count)
            var localAcc: Float = 0

            // Precompute smoothed tangents & calligraphic widths along this stroke
            var normPts: [SIMD2<Float>] = []
            normPts.reserveCapacity(c.count)
            for p in c {
                // Flip y so y increases downward (matching our Metal shader's top-down p coordinates!)
                let nx = (p.x - cx) * normScale
                let ny = -(p.y - cy) * normScale
                normPts.append(SIMD2(nx, ny))
            }

            // Compute raw widths and smooth with 3-tap box filter so nib width transitions are butter-smooth
            var widths = [Float](repeating: 0.036, count: c.count)
            var tangents = [SIMD2<Float>](repeating: SIMD2(1, 0), count: c.count)
            for i in 0..<c.count {
                let prev = normPts[max(i - 1, 0)]
                let next = normPts[min(i + 1, c.count - 1)]
                let d = next - prev
                let len = max(simd_length(d), 1e-5)
                let tang = d / len
                tangents[i] = tang
                // In top-down screen coords, tang.y > 0 is a DOWNSTROKE (fuller pressure!), tang.y < 0 is an UPSTROKE (slender!)
                let isComma = (si == 3)
                let baseW: Float = isComma ? 0.036 : 0.040
                let pressure = baseW + 0.011 * tang.y
                // Gentle natural taper at very start & very end of each stroke
                let frac = Float(i) / Float(c.count - 1)
                let startTaper = (si == 1) ? 1.0 : min(frac / 0.035, 1.0)
                let endTaper = (si == 0) ? 1.0 : min((1.0 - frac) / 0.045, 1.0)
                let endMin: Float = (isComma && frac > 0.5) ? 0.25 : 0.65
                let taper = (endMin + (1.0 - endMin) * min(startTaper, endTaper))
                widths[i] = pressure * taper
            }
            // Smooth widths 2 passes
            for _ in 0..<2 {
                var sm = widths
                for i in 1..<(c.count - 1) {
                    sm[i] = (widths[i - 1] + widths[i] * 2.0 + widths[i + 1]) * 0.25
                }
                widths = sm
            }

            for i in 0..<c.count {
                if i > 0 {
                    localAcc += simd_length(c[i] - c[i - 1])
                }
                let u = (accLen + localAcc) / max(totalLen, 1e-4)
                let tang = tangents[i]
                let norm = SIMD2<Float>(-tang.y, tang.x)
                let hw = widths[i]

                // Emit wide halo/ribbon quad pair (expanded 2.8x so GPU fragment shader draws crisp core + soft aura + drop shadow in 1 pass!)
                vertices.append(BrushVertex(position: normPts[i], normal: norm, progress: u, halfWidth: hw, side: -1.0, strokeIndex: Float(si)))
                vertices.append(BrushVertex(position: normPts[i], normal: norm, progress: u, halfWidth: hw, side:  1.0, strokeIndex: Float(si)))

                allSamples.append(CalligraphySample(pos: normPts[i], progress: u, tangent: tang))

                if i < c.count - 1 {
                    let v0 = baseVertOffset + UInt32(i * 2)
                    let v1 = v0 + 1
                    let v2 = v0 + 2
                    let v3 = v0 + 3
                    indices.append(contentsOf: [v0, v1, v2, v2, v1, v3])
                }
            }

            accLen += strokeLens[si]
            if si < curves.count - 1 {
                if si != 0 {
                    accLen += (si == 2 || si == 3) ? liftGap * 1.5 : liftGap * 0.60
                }
            }
        }

        self.samples = allSamples
        self.indexCount = indices.count
        self.vertexBuffer = device.makeBuffer(
            bytes: vertices,
            length: MemoryLayout<BrushVertex>.stride * vertices.count,
            options: .storageModeShared
        )!
        self.indexBuffer = device.makeBuffer(
            bytes: indices,
            length: MemoryLayout<UInt32>.stride * indices.count,
            options: .storageModeShared
        )!
    }

    /// Returns the exact normalized calligraphy-space position of the live moving pen tip at write progress u ∈ [0, 1].
    func penTip(at progress: Float) -> (pos: SIMD2<Float>, active: Float) {
        if progress <= 0.001 || progress >= 0.999 || samples.isEmpty {
            return (SIMD2(0, 0), 0.0)
        }
        // Binary search for closest sample
        var lo = 0
        var hi = samples.count - 1
        while lo < hi {
            let mid = (lo + hi) >> 1
            if samples[mid].progress < progress { lo = mid + 1 } else { hi = mid }
        }
        let s1 = samples[lo]
        if lo == 0 { return (s1.pos, 1.0) }
        let s0 = samples[lo - 1]
        let dp = s1.progress - s0.progress
        // If we are inside a brief pen-lift gap between strokes, fade nib briefly!
        if dp > 0.015 {
            return (s0.pos, 0.0)
        }
        let f = dp > 1e-5 ? max(0, min(1, (progress - s0.progress) / dp)) : 0
        let pos = s0.pos * (1.0 - f) + s1.pos * f
        return (pos, 1.0)
    }

    private static func catmullRomChain(_ pts: [SIMD2<Float>], samplesPerSeg: Int) -> [SIMD2<Float>] {
        guard pts.count >= 2 else { return pts }
        let p0 = pts[0] * 2.0 - pts[1]
        let pn = pts[pts.count - 1] * 2.0 - pts[pts.count - 2]
        let ext = [p0] + pts + [pn]
        var out: [SIMD2<Float>] = []
        out.reserveCapacity((pts.count - 1) * samplesPerSeg + 1)

        for i in 1..<(ext.count - 2) {
            let P0 = ext[i - 1], P1 = ext[i], P2 = ext[i + 1], P3 = ext[i + 2]
            let t0: Float = 0.0
            let t1 = t0 + pow(max(simd_length(P1 - P0), 1e-4), 0.5)
            let t2 = t1 + pow(max(simd_length(P2 - P1), 1e-4), 0.5)
            let t3 = t2 + pow(max(simd_length(P3 - P2), 1e-4), 0.5)

            let isLast = (i == ext.count - 3)
            let steps = isLast ? samplesPerSeg : (samplesPerSeg - 1)
            for s in 0...steps {
                let frac = Float(s) / Float(samplesPerSeg)
                let t = t1 + (t2 - t1) * frac
                let A1 = P0 * ((t1 - t) / (t1 - t0)) + P1 * ((t - t0) / (t1 - t0))
                let A2 = P1 * ((t2 - t) / (t2 - t1)) + P2 * ((t - t1) / (t2 - t1))
                let A3 = P2 * ((t3 - t) / (t3 - t2)) + P3 * ((t - t2) / (t3 - t2))
                let B1 = A1 * ((t2 - t) / (t2 - t0)) + A2 * ((t - t0) / (t2 - t0))
                let B2 = A2 * ((t3 - t) / (t3 - t1)) + A3 * ((t - t1) / (t3 - t1))
                let C  = B1 * ((t2 - t) / (t2 - t1)) + B2 * ((t - t1) / (t2 - t1))
                out.append(C)
            }
        }
        return out
    }
}
