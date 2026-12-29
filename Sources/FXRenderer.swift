import Foundation
import Metal
import MetalKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import simd

enum FXMode: Int32, CaseIterable {
    case gemini = 0
    case antigravity = 1
    case hello = 2
    case chatGPT = 3

    func duration(withHello: Bool, classic: Bool = false) -> Float {
        if !classic && self != .hello {
            return (withHello ? 2.35 : 1.45) + (self == .gemini ? 0 : 0.10)
        }
        switch self {
        case .gemini:      return withHello ? 3.55 : 2.55
        case .antigravity: return withHello ? 3.65 : 2.65
        case .chatGPT:     return withHello ? 3.65 : 2.65
        case .hello:       return 3.55
        }
    }

    var displayName: String {
        switch self {
        case .gemini:      return "Gemini"
        case .antigravity: return "ANTIGRAVITY"
        case .chatGPT:     return "ChatGPT"
        case .hello:       return "hello, Dede"
        }
    }

    var assetPrefix: String {
        switch self {
        case .gemini:      return "gemini"
        case .antigravity: return "antigravity"
        case .chatGPT:     return "chatgpt"
        case .hello:       return "hello"
        }
    }
}

struct FXUniforms {
    var resolution: SIMD2<Float>
    var time: Float
    var duration: Float
    var mode: Int32
    var dimStrength: Float
    var scaleFactor: Float
    var heroShiftY: Float
}

struct FXBrushUniforms {
    var resolution: SIMD2<Float>
    var centerOffset: SIMD2<Float>
    var penPos: SIMD2<Float>
    var scale: Float
    var writeProgress: Float
    var alpha: Float
    var time: Float
    var passKind: Float
    var penActive: Float
}

struct FXParticleData {
    var origin: SIMD2<Float>
    var velocity: SIMD2<Float>
    var color: SIMD4<Float>
    var timing: SIMD4<Float>
}

final class FXMetalResources {
    static let shared = FXMetalResources()

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let prismPipeline: MTLRenderPipelineState
    let greetingPipeline: MTLRenderPipelineState
    let knotPipeline: MTLRenderPipelineState
    let silverPipeline: MTLRenderPipelineState
    let silverNibPipeline: MTLRenderPipelineState
    let geminiLens: MTLTexture
    let antigravityLens: MTLTexture
    let geminiPipeline: MTLRenderPipelineState
    let antigravityPipeline: MTLRenderPipelineState
    let helloBackdropPipeline: MTLRenderPipelineState
    let particlePipeline: MTLRenderPipelineState
    let brushPipeline: MTLRenderPipelineState
    let penNibPipeline: MTLRenderPipelineState

    let geminiAlbedo: MTLTexture
    let geminiSDF: MTLTexture
    let antigravityAlbedo: MTLTexture
    let antigravitySDF: MTLTexture
    let calligraphy: HelloCalligraphyGeometry

    private init() {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let queue = dev.makeCommandQueue() else {
            fatalError("Metal GPU is unavailable on this Mac.")
        }
        self.device = dev
        self.commandQueue = queue

        do {
            let library = try dev.makeLibrary(source: FXShaders.source + "\n" + Prism.source + "\n" + Knot.source + "\n" + GreetingLayout.source, options: nil)
            guard let fullVert = library.makeFunction(name: "fullscreenVertex"),
                  let textVert = library.makeFunction(name: "greetingVertex"),
                  let textFrag = library.makeFunction(name: "greetingFragment"),
                  let knotFrag = library.makeFunction(name: "knotFragment"),
                  let prismFrag = library.makeFunction(name: "prismFragment"),
                  let silverVert = library.makeFunction(name: "silverVertex"),
                  let silverFrag = library.makeFunction(name: "silverFragment"),
                  let silverNibFrag = library.makeFunction(name: "silverNib"),
                  let gemFrag = library.makeFunction(name: "geminiFragment"),
                  let agFrag = library.makeFunction(name: "antigravityFragment"),
                  let helloFrag = library.makeFunction(name: "helloBackdropFragment"),
                  let partVert = library.makeFunction(name: "particleVertex"),
                  let partFrag = library.makeFunction(name: "particleFragment"),
                  let brushVert = library.makeFunction(name: "brushVertex"),
                  let brushFrag = library.makeFunction(name: "brushFragment"),
                  let nibVert = library.makeFunction(name: "penNibVertex"),
                  let nibFrag = library.makeFunction(name: "penNibFragment") else {
                fatalError("Missing Metal shader entry points.")
            }

            let makeOpaquePass: (MTLFunction) -> MTLRenderPipelineDescriptor = { frag in
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = fullVert
                d.fragmentFunction = frag
                d.colorAttachments[0].pixelFormat = .bgra8Unorm
                return d
            }

            let makePremulBlendPass: (MTLFunction, MTLFunction) -> MTLRenderPipelineDescriptor = { vFn, fFn in
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = vFn
                d.fragmentFunction = fFn
                d.colorAttachments[0].pixelFormat = .bgra8Unorm
                let att = d.colorAttachments[0]!
                att.isBlendingEnabled = true
                att.rgbBlendOperation = .add
                att.alphaBlendOperation = .add
                att.sourceRGBBlendFactor = .one
                att.destinationRGBBlendFactor = .oneMinusSourceAlpha
                att.sourceAlphaBlendFactor = .one
                att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return d
            }

            self.greetingPipeline = try dev.makeRenderPipelineState(descriptor: makePremulBlendPass(textVert, textFrag))
            self.knotPipeline = try dev.makeRenderPipelineState(descriptor: makeOpaquePass(knotFrag))
            self.prismPipeline = try dev.makeRenderPipelineState(descriptor: makeOpaquePass(prismFrag))
            self.silverPipeline = try dev.makeRenderPipelineState(descriptor: makePremulBlendPass(silverVert, silverFrag))
            self.silverNibPipeline = try dev.makeRenderPipelineState(descriptor: makePremulBlendPass(nibVert, silverNibFrag))
            self.geminiPipeline = try dev.makeRenderPipelineState(descriptor: makeOpaquePass(gemFrag))
            self.antigravityPipeline = try dev.makeRenderPipelineState(descriptor: makeOpaquePass(agFrag))
            self.helloBackdropPipeline = try dev.makeRenderPipelineState(descriptor: makeOpaquePass(helloFrag))
            self.particlePipeline = try dev.makeRenderPipelineState(descriptor: makePremulBlendPass(partVert, partFrag))
            self.brushPipeline = try dev.makeRenderPipelineState(descriptor: makePremulBlendPass(brushVert, brushFrag))
            self.penNibPipeline = try dev.makeRenderPipelineState(descriptor: makePremulBlendPass(nibVert, nibFrag))
        } catch {
            fatalError("Failed to compile Metal shaders: \(error)")
        }

        self.geminiLens = Self.loadSDFTexture(device: dev, prefix: "gemini", suffix: "lens")
        self.antigravityLens = Self.loadSDFTexture(device: dev, prefix: "antigravity", suffix: "lens")
        self.geminiAlbedo = Self.loadAlbedoTexture(device: dev, prefix: "gemini")
        self.geminiSDF = Self.loadSDFTexture(device: dev, prefix: "gemini")
        self.antigravityAlbedo = Self.loadAlbedoTexture(device: dev, prefix: "antigravity")
        self.antigravitySDF = Self.loadSDFTexture(device: dev, prefix: "antigravity")
        self.calligraphy = HelloCalligraphyGeometry(device: dev)
    }

    static func locateAsset(_ filename: String) -> URL {
        if let url = Bundle.main.url(forResource: (filename as NSString).deletingPathExtension,
                                     withExtension: (filename as NSString).pathExtension) {
            return url
        }
        let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let candidates = [
            exeDir.appendingPathComponent("../Resources").appendingPathComponent(filename),
            exeDir.appendingPathComponent("../Assets").appendingPathComponent(filename),
            exeDir.appendingPathComponent("Assets").appendingPathComponent(filename)
        ]
        for c in candidates where FileManager.default.fileExists(atPath: c.path) {
            return c
        }
        fatalError("Could not locate asset: \(filename)")
    }

    private static func loadAlbedoTexture(device: MTLDevice, prefix: String) -> MTLTexture {
        let url = locateAsset("\(prefix)_albedo.png")
        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [
            .SRGB: false,
            .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
            .textureStorageMode: NSNumber(value: MTLStorageMode.shared.rawValue)
        ]
        return try! loader.newTexture(URL: url, options: options)
    }

    private static func loadSDFTexture(device: MTLDevice, prefix: String, suffix: String = "sdf_rgba16f") -> MTLTexture {
        let url = locateAsset("\(prefix)_\(suffix).bin")
        let data = try! Data(contentsOf: url)
        let size = 512
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: size,
            height: size,
            mipmapped: false
        )
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        let tex = device.makeTexture(descriptor: desc)!
        data.withUnsafeBytes { raw in
            tex.replace(
                region: MTLRegionMake2D(0, 0, size, size),
                mipmapLevel: 0,
                withBytes: raw.baseAddress!,
                bytesPerRow: size * 8
            )
        }
        return tex
    }

    func buildParticleBuffer(for mode: FXMode, seed: UInt64 = 0x5EED_CAFE, greeting: GreetingLayout? = nil) -> (MTLBuffer, Int) {
        var rng = SeededRNG(state: seed ^ UInt64(mode.rawValue + 1) &* 0x1111_2222_3333_4444)
        var particles: [FXParticleData] = []

        let cRed    = SIMD3<Float>(1.00, 0.31, 0.30)
        let cYellow = SIMD3<Float>(1.00, 0.81, 0.11)
        let cGreen  = SIMD3<Float>(0.17, 0.82, 0.46)
        let cBlue   = SIMD3<Float>(0.25, 0.58, 1.00)
        let cCyan   = SIMD3<Float>(0.36, 0.82, 1.00)
        let cWhite  = SIMD3<Float>(0.94, 0.97, 1.00)

        if mode == .gemini || mode == .chatGPT {
            let count = 96
            particles.reserveCapacity(count)
            for i in 0..<count {
                let baseAngle = (Float(i) / Float(count)) * Float.pi * 2.0 + rng.range(-0.18, 0.18)
                let dir = SIMD2<Float>(cos(baseAngle), sin(baseAngle))

                var col: SIMD3<Float>
                let deg = (atan2(dir.y, dir.x) * 180.0 / Float.pi + 360.0).truncatingRemainder(dividingBy: 360.0)
                if deg >= 225 && deg < 315 {
                    col = mix3(cRed, cYellow, rng.range(0, 0.35))
                } else if deg >= 135 && deg < 225 {
                    col = mix3(cYellow, cGreen, rng.range(0, 0.3))
                } else if deg >= 45 && deg < 135 {
                    col = mix3(cGreen, cBlue, rng.range(0, 0.35))
                } else {
                    col = mix3(cBlue, cCyan, rng.range(0, 0.35))
                }
                if i % 6 == 0 { col = mix3(col, cWhite, 0.55) }

                let isSparkle = (i % 3 != 0)
                let speed = isSparkle ? rng.range(0.14, 0.38) : rng.range(0.10, 0.32)
                let startR = rng.range(0.01, 0.05)
                let delay = rng.range(0.32, 0.85)
                let life = rng.range(1.45, 2.35)
                let size = isSparkle ? rng.range(0.011, 0.024) : rng.range(0.006, 0.014)

                particles.append(FXParticleData(
                    origin: dir * startR,
                    velocity: dir * speed,
                    color: SIMD4<Float>(col.x, col.y, col.z, isSparkle ? 0.0 : 1.0),
                    timing: SIMD4<Float>(delay, life, size, rng.nextFloat())
                ))
            }
        } else if mode == .antigravity {
            let count = 128
            particles.reserveCapacity(count)
            for _ in 0..<count {
                let kindRoll = rng.nextFloat()
                let kind: Float = kindRoll < 0.56 ? 1.0 : (kindRoll < 0.84 ? 2.0 : 0.0)

                let spreadX = rng.range(-0.24, 0.24) * (0.45 + 0.55 * rng.nextFloat())
                let spawnY = rng.range(0.06, 0.22)
                let vx = spreadX * rng.range(0.12, 0.45) + rng.range(-0.02, 0.02)
                let vy = kind > 1.5 ? rng.range(0.85, 1.40) : rng.range(0.45, 1.02)

                let col: SIMD3<Float>
                if spreadX < -0.05 && rng.nextFloat() < 0.52 {
                    col = rng.nextFloat() < 0.5 ? cGreen : cYellow
                } else if spreadX > 0.04 && rng.nextFloat() < 0.42 {
                    col = rng.nextFloat() < 0.55 ? cRed : cYellow
                } else {
                    col = rng.nextFloat() < 0.45 ? cCyan : cBlue
                }

                let delay = rng.range(0.04, 1.95)
                let life = rng.range(1.20, 2.00)
                let size: Float
                if kind > 1.5 { size = rng.range(0.010, 0.018) }
                else if kind < 0.5 { size = rng.range(0.010, 0.017) }
                else { size = rng.range(0.006, 0.016) }

                particles.append(FXParticleData(
                    origin: SIMD2<Float>(spreadX, spawnY),
                    velocity: SIMD2<Float>(vx, vy),
                    color: SIMD4<Float>(col.x, col.y, col.z, kind),
                    timing: SIMD4<Float>(delay, life, size, rng.nextFloat())
                ))
            }
        } else {
            // STANDALONE APPLE "hello, Dede": 90 sparkling ink-trail motes spawning along the cursive script!
            let count = 90
            particles.reserveCapacity(count)
            let writeStart: Float = 0.16
            let writeDur: Float = 2.15
            let scale: Float = 0.23
            for i in 0..<count {
                let u = Float(i) / Float(count)
                let tip = calligraphy.penTip(at: max(0.01, min(0.99, u)))
                let origin = (greeting?.trail(at: u) ?? tip.pos * scale) + SIMD2<Float>(rng.range(-0.012, 0.012), rng.range(-0.012, 0.012))
                let angle = rng.range(0, Float.pi * 2.0)
                let vel = SIMD2<Float>(cos(angle), sin(angle)) * rng.range(0.025, 0.085)

                // Match ink palette along u!
                let palette = [cBlue, cGreen, cYellow, cRed, SIMD3<Float>(0.55, 0.42, 1.0)]
                let ci = min(palette.count - 1, Int(u * Float(palette.count)))
                let col = (i % 5 == 0) ? mix3(palette[ci], cWhite, 0.50) : palette[ci]

                let delay = writeStart + u * writeDur + rng.range(0.0, 0.08)
                let life = rng.range(0.85, 1.45)
                let isSparkle = (i % 3 != 0)
                let size = isSparkle ? rng.range(0.009, 0.020) : rng.range(0.005, 0.011)

                particles.append(FXParticleData(
                    origin: origin,
                    velocity: vel,
                    color: SIMD4<Float>(col.x, col.y, col.z, isSparkle ? 0.0 : 1.0),
                    timing: SIMD4<Float>(delay, life, size, rng.nextFloat())
                ))
            }
        }

        let buf = device.makeBuffer(
            bytes: particles,
            length: MemoryLayout<FXParticleData>.stride * particles.count,
            options: .storageModeShared
        )!
        return (buf, particles.count)
    }

    private func mix3(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        a * (1.0 - t) + b * t
    }

    /// Shared encoder helper used by BOTH live 120fps MTKView and offline GPU verification renderer!
    func encodeFrame(
        encoder enc: MTLRenderCommandEncoder,
        mode: FXMode,
        withHello: Bool,
        resolution: SIMD2<Float>,
        time: Float,
        dimStrength: Float,
        scaleFactor: Float,
        particleBuffer: MTLBuffer?,
        particleCount: Int,
        classic: Bool = false,
        greeting: GreetingLayout? = nil
    ) {
        let modern = !classic && mode != .hello
        let dur = mode.duration(withHello: withHello, classic: classic)
        let heroShiftY: Float = (mode != .hello && withHello) ? (modern ? 0.047 : 0.072) : 0.0
        var uniforms = FXUniforms(
            resolution: resolution,
            time: time,
            duration: dur,
            mode: mode.rawValue,
            dimStrength: dimStrength,
            scaleFactor: scaleFactor,
            heroShiftY: heroShiftY
        )

        // Pass 1: Hero Icon / Aurora Backdrop
        if mode == .chatGPT {
            enc.setRenderPipelineState(knotPipeline)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<FXUniforms>.stride, index: 0)
            var classicFlag: UInt32 = classic ? 1 : 0
            enc.setFragmentBytes(&classicFlag, length: MemoryLayout<UInt32>.stride, index: 1)
        } else if modern {
            enc.setRenderPipelineState(prismPipeline)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<FXUniforms>.stride, index: 0)
            enc.setFragmentTexture(mode == .gemini ? geminiLens : antigravityLens, index: 0)
        } else if mode == .gemini {
            enc.setRenderPipelineState(geminiPipeline)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<FXUniforms>.stride, index: 0)
            enc.setFragmentTexture(geminiAlbedo, index: 0)
            enc.setFragmentTexture(geminiSDF, index: 1)
        } else if mode == .antigravity {
            enc.setRenderPipelineState(antigravityPipeline)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<FXUniforms>.stride, index: 0)
            enc.setFragmentTexture(antigravityAlbedo, index: 0)
            enc.setFragmentTexture(antigravitySDF, index: 1)
        } else {
            enc.setRenderPipelineState(helloBackdropPipeline)
            enc.setFragmentBytes(&uniforms, length: MemoryLayout<FXUniforms>.stride, index: 0)
        }
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // The original effects and standalone login greeting keep their particle pass.
        if !modern, let particleBuffer {
            if mode == .chatGPT { uniforms.mode = FXMode.gemini.rawValue }
            enc.setRenderPipelineState(particlePipeline)
            enc.setVertexBytes(&uniforms, length: MemoryLayout<FXUniforms>.stride, index: 0)
            enc.setVertexBuffer(particleBuffer, offset: 0, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: particleCount)
        }

        // Pass 3: Apple-Style Live Handwritten Cursive "hello, Dede"!
        let showHello = (mode == .hello) || withHello
        if showHello {
            let writeStart: Float = modern ? (mode == .gemini ? 0.48 : 0.56) : ((mode == .hello) ? 0.16 : (mode == .gemini ? 0.78 : 0.84))
            let writeDur: Float   = modern ? 1.16 : ((mode == .hello) ? 2.15 : 1.72)
            let rawP = max(0.0, min(1.0, (time - writeStart) / writeDur))
            // Silky organic calligraphic pacing (smooth start & flourish finish, steady flowing middle)
            let legacyProgress: Float = rawP < 0.08
                ? (rawP / 0.08) * (rawP / 0.08) * 0.08
                : (rawP > 0.90
                    ? 0.90 + (1.0 - pow(1.0 - (rawP - 0.90) / 0.10, 2.0)) * 0.10
                    : rawP)

            let writeP = modern ? rawP - 0.050 * sin(rawP * 2 * Float.pi) : legacyProgress
            let fadeIn = max(0.0, min(1.0, (time - writeStart) / 0.12))
            let exitStart = dur - (modern ? 0.47 : 0.62)
            let exitP = max(0.0, min(1.0, (time - exitStart) / (modern ? 0.47 : 0.60)))
            let smoothExit = exitP * exitP * (3.0 - 2.0 * exitP)
            let fadeOut = 1.0 - (modern ? smoothExit : exitP * exitP * exitP)
            let brushAlpha = fadeIn * fadeOut

            if brushAlpha > 0.002 && writeP > 0.001 {
                let scale: Float = modern ? 0.057 : ((mode == .hello) ? 0.230 : 0.132)
                let baseY: Float = modern ? 0.103 : ((mode == .hello) ? 0.000 : (mode == .gemini ? 0.188 : 0.200))
                // Gentle weightless upward drift on exit (stronger in Antigravity mode!)
                let exitLift: Float = modern ? -0.014 * smoothExit : -(mode == .antigravity ? 0.040 : 0.014) * exitP * exitP
                let centerOffset = SIMD2<Float>(0.0, baseY + exitLift)

                if let greeting {
                    var text = GreetingUniforms(resolution: resolution, center: centerOffset,
                                                size: greeting.dimensions, progress: writeP,
                                                alpha: brushAlpha, time: time, silver: modern ? 1 : 0)
                    enc.setRenderPipelineState(greetingPipeline)
                    enc.setVertexBytes(&text, length: MemoryLayout<GreetingUniforms>.stride, index: 0)
                    enc.setFragmentBytes(&text, length: MemoryLayout<GreetingUniforms>.stride, index: 0)
                    enc.setFragmentTexture(greeting.ink, index: 0)
                    enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                    return
                }
                var tip = calligraphy.penTip(at: writeP)
                if modern {
                    // Match the additional word space in silverVertex.
                    tip.pos.x += tip.pos.x < 0 ? -0.073 : 0.073
                }
                let nibEnv = (writeP > 0.005 && writeP < 0.992)
                    ? tip.active * min(1.0, writeP / 0.04) * min(1.0, (1.0 - writeP) / 0.05)
                    : 0.0

                // 3a. Shadow + Chromatic Aura Glow Pass
                var bUniforms = FXBrushUniforms(
                    resolution: resolution,
                    centerOffset: centerOffset,
                    penPos: tip.pos,
                    scale: scale,
                    writeProgress: writeP,
                    alpha: brushAlpha,
                    time: time,
                    passKind: 0.0,
                    penActive: nibEnv
                )
                enc.setRenderPipelineState(modern ? silverPipeline : brushPipeline)
                enc.setVertexBuffer(calligraphy.vertexBuffer, offset: 0, index: 0)
                enc.setVertexBytes(&bUniforms, length: MemoryLayout<FXBrushUniforms>.stride, index: 1)
                enc.setFragmentBytes(&bUniforms, length: MemoryLayout<FXBrushUniforms>.stride, index: 1)
                enc.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: calligraphy.indexCount,
                    indexType: .uint32,
                    indexBuffer: calligraphy.indexBuffer,
                    indexBufferOffset: 0
                )

                // 3b. Crisp 3D Glossy Apple Liquid Calligraphy Core Pass
                bUniforms.passKind = 1.0
                enc.setVertexBytes(&bUniforms, length: MemoryLayout<FXBrushUniforms>.stride, index: 1)
                enc.setFragmentBytes(&bUniforms, length: MemoryLayout<FXBrushUniforms>.stride, index: 1)
                enc.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: calligraphy.indexCount,
                    indexType: .uint32,
                    indexBuffer: calligraphy.indexBuffer,
                    indexBufferOffset: 0
                )

                // 3c. Radiant Live Starlight Pen Nib (✦) gliding along the tip while writing!
                if nibEnv > 0.01 {
                    enc.setRenderPipelineState(modern ? silverNibPipeline : penNibPipeline)
                    enc.setVertexBytes(&bUniforms, length: MemoryLayout<FXBrushUniforms>.stride, index: 0)
                    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
                }
            }
        }
    }
}

struct SeededRNG {
    var state: UInt64
    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func nextFloat() -> Float { Float(nextUInt64() >> 40) / Float(1 << 24) }
    mutating func range(_ lo: Float, _ hi: Float) -> Float { lo + (hi - lo) * nextFloat() }
}

// MARK: - Live MTKView Delegate Renderer

@MainActor
final class FXViewRenderer: NSObject, MTKViewDelegate {
    private let res = FXMetalResources.shared
    private let mode: FXMode
    private let withHello: Bool
    private let dimStrength: Float
    private let classic: Bool
    private let greeting: GreetingLayout?
    private let particleBuffer: MTLBuffer?
    private let particleCount: Int
    private var startTime: CFTimeInterval?
    private let onComplete: () -> Void
    private var completed = false

    init(mode: FXMode, withHello: Bool, dimStrength: Float, onComplete: @escaping () -> Void) {
        self.mode = mode
        self.withHello = withHello
        self.dimStrength = dimStrength
        let seed = UInt64(bitPattern: Int64(Date().timeIntervalSinceReferenceDate * 10000))
        let classic = FXSettings.shared.classic
        self.classic = classic
        let layout = withHello ? GreetingLayout(text: FXSettings.shared.greeting, mode: mode,
                                                classic: classic, resources: res) : nil
        self.greeting = layout
        let built = (classic || mode == .hello) ? res.buildParticleBuffer(for: mode, seed: seed, greeting: layout) : nil
        self.particleBuffer = built?.0
        self.particleCount = built?.1 ?? 0
        self.onComplete = onComplete
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if startTime == nil { startTime = now }
        let elapsed = Float(now - (startTime ?? now))
        if elapsed >= mode.duration(withHello: withHello, classic: classic) {
            if !completed {
                completed = true
                view.isPaused = true
                DispatchQueue.main.async { [onComplete] in onComplete() }
            }
            return
        }

        guard let drawable = view.currentDrawable,
              let rpd = view.currentRenderPassDescriptor,
              let cmd = res.commandQueue.makeCommandBuffer() else {
            return
        }

        rpd.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].storeAction = .store

        guard let enc = cmd.makeRenderCommandEncoder(descriptor: rpd) else { return }

        let size = view.drawableSize
        res.encodeFrame(
            encoder: enc,
            mode: mode,
            withHello: withHello,
            resolution: SIMD2<Float>(Float(size.width), Float(size.height)),
            time: elapsed,
            dimStrength: dimStrength,
            scaleFactor: Float(view.window?.backingScaleFactor ?? 2.0),
            particleBuffer: particleBuffer,
            particleCount: particleCount,
            classic: classic,
            greeting: greeting
        )

        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }
}

// MARK: - Offscreen Headless GPU Verification Renderer (--render-test)

enum FXOffscreenTester {
    static func renderContactSheets(outputDir: String, message: String, classic: Bool) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

        let res = FXMetalResources.shared
        let width = 1200
        let height = 750

        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        texDesc.usage = [.renderTarget, .shaderRead]
        texDesc.storageMode = .shared
        let targetTex = res.device.makeTexture(descriptor: texDesc)!

        let specs: [(FXMode, [Float], Int)] = [
            (.gemini,      [0.18, 0.35, 0.66, 1.15, 1.76, 2.10], 4),
            (.antigravity, [0.21, 0.40, 0.73, 1.25, 1.83, 2.20], 4),
            (.chatGPT,     [0.16, 0.31, 0.64, 1.15, 1.86, 2.20], 4),
            (.hello,       [0.45, 0.95, 1.45, 1.95, 2.55, 3.15], 4)
        ]

        for (mode, times, heroIdx) in specs {
            let layout = GreetingLayout(text: message, mode: mode, classic: classic, resources: res)
            let (pBuf, pCount) = res.buildParticleBuffer(for: mode, seed: 0x4242_CAFE, greeting: layout)
            var rawFrames: [[UInt8]] = []

            for t in (classic && mode != .hello ? [0.20, 0.65, 1.22, 1.83, 2.75, 3.19] : times) {
                let rpd = MTLRenderPassDescriptor()
                rpd.colorAttachments[0].texture = targetTex
                rpd.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
                rpd.colorAttachments[0].loadAction = .clear
                rpd.colorAttachments[0].storeAction = .store

                let cmd = res.commandQueue.makeCommandBuffer()!
                let enc = cmd.makeRenderCommandEncoder(descriptor: rpd)!
                res.encodeFrame(
                    encoder: enc,
                    mode: mode,
                    withHello: true,
                    resolution: SIMD2<Float>(Float(width), Float(height)),
                    time: t,
                    dimStrength: 0.0,
                    scaleFactor: 2.0,
                    particleBuffer: pBuf,
                    particleCount: pCount,
                    classic: classic,
                    greeting: layout
                )
                enc.endEncoding()
                cmd.commit()
                cmd.waitUntilCompleted()

                var bgra = [UInt8](repeating: 0, count: width * height * 4)
                targetTex.getBytes(&bgra, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
                if mode != .hello {
                    writeSingleComposite(bgra: bgra, width: width, height: height, darkBg: true,
                                         outPath: "\(outputDir)/\(mode.assetPrefix)_t\(t).png")
                }
                rawFrames.append(bgra)
            }

            writeContactSheet(frames: rawFrames, frameW: width, frameH: height, darkBg: true,
                              outPath: "\(outputDir)/\(mode.assetPrefix)_sheet_dark.png")
            writeSingleComposite(bgra: rawFrames[heroIdx], width: width, height: height, darkBg: true,
                                 outPath: "\(outputDir)/\(mode.assetPrefix)_hero_dark.png")
            writeSingleComposite(bgra: rawFrames[heroIdx], width: width, height: height, darkBg: false,
                                 outPath: "\(outputDir)/\(mode.assetPrefix)_hero_light.png")
        }
        print("Offscreen GPU verification sheets written to \(outputDir)")
    }

    private static func wallpaperColor(x: Int, y: Int, w: Int, h: Int, dark: Bool) -> (Float, Float, Float) {
        let u = Float(x) / Float(w)
        let v = Float(y) / Float(h)
        if dark {
            let r = 0.05 + 0.07 * u * (1.0 - v) + 0.04 * sin(u * 3.14) * (1.0 - v)
            let g = 0.07 + 0.08 * (1.0 - u) * v + 0.05 * (1.0 - abs(v - 0.45))
            let b = 0.14 + 0.12 * (1.0 - v * 0.6) + 0.06 * sin((u + v) * 3.0)
            return (r, g, b)
        } else {
            let r = 0.86 + 0.08 * u - 0.04 * v
            let g = 0.89 + 0.05 * (1.0 - v)
            let b = 0.95 - 0.05 * v + 0.03 * u
            return (r, g, b)
        }
    }

    private static func compositePixel(b: UInt8, g: UInt8, r: UInt8, a: UInt8, bg: (Float, Float, Float)) -> (UInt8, UInt8, UInt8) {
        let sr = Float(r) / 255.0
        let sg = Float(g) / 255.0
        let sb = Float(b) / 255.0
        let sa = Float(a) / 255.0
        let or = min(max(sr + (1.0 - sa) * bg.0, 0.0), 1.0)
        let og = min(max(sg + (1.0 - sa) * bg.1, 0.0), 1.0)
        let ob = min(max(sb + (1.0 - sa) * bg.2, 0.0), 1.0)
        return (UInt8(or * 255.0 + 0.5), UInt8(og * 255.0 + 0.5), UInt8(ob * 255.0 + 0.5))
    }

    private static func writeSingleComposite(bgra: [UInt8], width: Int, height: Int, darkBg: Bool, outPath: String) {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let bg = wallpaperColor(x: x, y: y, w: width, h: height, dark: darkBg)
                let (or, og, ob) = compositePixel(b: bgra[idx], g: bgra[idx + 1], r: bgra[idx + 2], a: bgra[idx + 3], bg: bg)
                rgba[idx] = or; rgba[idx + 1] = og; rgba[idx + 2] = ob; rgba[idx + 3] = 255
            }
        }
        savePNG(rgba: rgba, width: width, height: height, path: outPath)
    }

    private static func writeContactSheet(frames: [[UInt8]], frameW: Int, frameH: Int, darkBg: Bool, outPath: String) {
        let cols = 3, rows = 2, scale = 2
        let cw = frameW / scale, ch = frameH / scale
        let sheetW = cols * cw, sheetH = rows * ch
        var rgba = [UInt8](repeating: 255, count: sheetW * sheetH * 4)

        for (fi, bgra) in frames.prefix(cols * rows).enumerated() {
            let col = fi % cols, row = fi / cols
            for y in 0..<ch {
                for x in 0..<cw {
                    let sx = x * scale, sy = y * scale
                    let sIdx = (sy * frameW + sx) * 4
                    let bg = wallpaperColor(x: sx, y: sy, w: frameW, h: frameH, dark: darkBg)
                    let (or, og, ob) = compositePixel(b: bgra[sIdx], g: bgra[sIdx + 1], r: bgra[sIdx + 2], a: bgra[sIdx + 3], bg: bg)
                    let dIdx = ((row * ch + y) * sheetW + (col * cw + x)) * 4
                    rgba[dIdx] = or; rgba[dIdx + 1] = og; rgba[dIdx + 2] = ob; rgba[dIdx + 3] = 255
                }
            }
        }
        savePNG(rgba: rgba, width: sheetW, height: sheetH, path: outPath)
    }

    private static func savePNG(rgba: [UInt8], width: Int, height: Int, path: String) {
        let cs = CGColorSpaceCreateDeviceRGB()
        var mutable = rgba
        let ctx = CGContext(
            data: &mutable,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let cgImage = ctx.makeImage()!
        let url = URL(fileURLWithPath: path) as CFURL
        let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, cgImage, nil)
        CGImageDestinationFinalize(dest)
    }
}
