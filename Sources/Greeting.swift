import AppKit
import CoreText
import Metal

/// Kept outside the settings singleton so rendering tools do not read anyone's preferences.
enum GreetingText {
    static let original = "hello, Dede"

    static func normalized(_ value: String) -> String {
        let trimmed = value.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? original : trimmed
    }
}

struct GreetingUniforms {
    var resolution: SIMD2<Float>
    var center: SIMD2<Float>
    var size: SIMD2<Float>
    var progress: Float
    var alpha: Float
    var time: Float
    var silver: Float
}

/// Shape once per playback. The original greeting keeps its hand-drawn spline path.
/// Core Text handles shaping, diacritics and font fallback for edited greetings.
final class GreetingLayout {
    let ink: MTLTexture
    let dimensions: SIMD2<Float>
    private let baselines: [Float]

    init?(text: String, mode: FXMode, classic: Bool, resources: FXMetalResources) {
        let text = GreetingText.normalized(text)
        guard text != GreetingText.original else { return nil }
        let fontSize: CGFloat = 224
        let script = NSFont(name: "SnellRoundhand-Bold", size: fontSize)
            ?? NSFont.systemFont(ofSize: fontSize, weight: .medium)
        let han = NSFont(name: "KaitiSC-Regular", size: fontSize * 0.80)
            ?? NSFont(name: "PingFangSC-Regular", size: fontSize * 0.76)
            ?? NSFont.systemFont(ofSize: fontSize * 0.76, weight: .medium)
        let attributed = NSMutableAttributedString(string: text, attributes: [
            .font: script, .foregroundColor: NSColor.white
        ])
        let range = NSRange(location: 0, length: attributed.length)
        let cjk = try? NSRegularExpression(pattern: #"[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}\u3000-\u303F\uFF01-\uFF60]+"#)
        cjk?.enumerateMatches(in: text, range: range) { match, _, _ in
            if let match { attributed.addAttribute(.font, value: han, range: match.range) }
        }
        let line = CTLineCreateWithAttributedString(attributed)
        let bounds = CTLineGetImageBounds(line, nil).integral
        guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else { return nil }
        let login = mode == .hello
        let maxWidth: CGFloat = login ? 0.86 : (classic ? 0.66 : 0.54)
        let maxHeight: CGFloat = login ? 0.22 : (classic ? 0.125 : 0.060)
        let fit = min(maxHeight / max(bounds.height, fontSize * 0.76), maxWidth / bounds.width)
        let zoom = min(1, 3970 / bounds.width, 768 / bounds.height)
        let pad = max(6, Int(ceil(0.135 * min(fontSize, bounds.height) * zoom)))
        let width = Int(ceil(bounds.width * zoom)) + pad * 2
        let height = Int(ceil(bounds.height * zoom)) + pad * 2
        let pitch = width * 4
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: pitch, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let ptr = context.data else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: CGFloat(pad), y: CGFloat(pad))
        context.scaleBy(x: zoom, y: zoom)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: -bounds.minX, y: -bounds.minY)
        CTLineDraw(line, context)

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width,
                                                            height: height, mipmapped: true)
        desc.usage = .shaderRead
        desc.storageMode = .shared
        guard let texture = resources.device.makeTexture(descriptor: desc),
              let cmd = resources.commandQueue.makeCommandBuffer(),
              let blit = cmd.makeBlitCommandEncoder() else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: ptr, bytesPerRow: pitch)
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        cmd.commit()
        ink = texture
        dimensions = SIMD2(Float(width), Float(height)) * Float(fit / zoom)

        // Let login particles follow the ink of the new glyphs, including spaces.
        var samples = [Float](repeating: 0, count: login ? width : 0)
        if login {
            let bytes = ptr.assumingMemoryBound(to: UInt8.self)
            for x in 0..<width {
                var ySum = 0, count = 0
                for y in 0..<height where bytes[y * pitch + x * 4 + 3] > 90 {
                    ySum += y
                    count += 1
                }
                if count > 0 { samples[x] = Float(ySum) / Float(count * height) - 0.5 }
            }
        }
        baselines = samples
    }

    func trail(at fraction: Float) -> SIMD2<Float> {
        let index = max(0, min(Int(fraction * Float(baselines.count)), baselines.count - 1))
        let y = baselines.isEmpty ? 0 : baselines[index]
        return SIMD2(fraction - 0.5, y) * dimensions
    }

    static let source = #"""
struct GreetingUniforms {
    float2 resolution, center, size;
    float progress, alpha, time, silver;
};

vertex FullscreenOut greetingVertex(uint id [[vertex_id]], constant GreetingUniforms& g [[buffer(0)]]) {
    float2 tex = float2(float(id & 1), float(id >> 1));
    float2 offset = g.center + (tex-0.5)*g.size;
    float2 clip = offset * float2(2,-2) * min(g.resolution.x,g.resolution.y)/g.resolution;
    FullscreenOut o;
    o.position = float4(clip,0,1);
    o.uv = tex;
    return o;
}

fragment float4 greetingFragment(FullscreenOut in [[stage_in]], constant GreetingUniforms& g [[buffer(0)]],
                                 texture2d<float> glyphs [[texture(0)]]) {
    constexpr sampler s(address::clamp_to_zero, filter::linear, mip_filter::linear);
    bool silver = g.silver>0.5;
    float2 uv=in.uv;
    float ratio=g.size.y/g.size.x;
    float edge=g.progress*1.16-0.08;
    float along=edge-uv.x + (uv.y-0.5)*min(0.14,0.24*ratio);
    float reveal=smoothstep(-0.021,0.034,along);
    float front=beam(along*24.0)*smoothstep(0.0,0.09,g.progress)*(1.0-smoothstep(0.89,1.0,g.progress));
    uv.y -= (1.0-smoothstep(-0.03,0.15,along))*0.063;
    float4 texel=glyphs.sample(s,uv);
    float2 stepUV=1.0/(g.size*min(g.resolution.x,g.resolution.y));
    float radius=max(0.69,0.018/stepUV.y);
    float2 delta=radius*stepUV;
    float2 shadowUV=uv-float2(0.0,delta.y*0.68);
    float blur=0.0;
    for(int i=0;i<8;i++) {
        float theta=0.78539816*float(i);
        blur+=glyphs.sample(s,shadowUV+delta*float2(cos(theta),sin(theta)),bias(0.85)).a;
    }
    float shade=sat(blur*0.22 + glyphs.sample(s,shadowUV,bias(1.7)).a*0.39);
    float3 mist=mix(float3(0.68,0.84,1),float3(1,0.989,1),0.56+0.44*cos(5.1*uv.x-2.0*g.time));
    float3 ink = silver ? mist : helloInkColor(uv.x,g.time);
    ink=mix(ink,float3(1.0),sat(front*0.8+0.10*(1.0-uv.y)));
    float3 glyph=texel.rgb/max(0.001,texel.a);
    float chroma=max(max(glyph.r,glyph.g),glyph.b)-min(min(glyph.r,glyph.g),glyph.b);
    ink=mix(ink,glyph,smoothstep(0.06,0.14,chroma));
    float4 out=paint(float3(0.023,0.035,0.11),shade*0.76);
    if (!silver) out=overPremul(out,paint(ink,0.22*shade));
    out=overPremul(out,paint(ink,texel.a));
    out=overPremul(out,paint(float3(0.88,0.98,1.0),front*shade*0.67));
    return out * (reveal*g.alpha);
}
"""#
}
