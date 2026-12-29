import Foundation
import AppKit
import Metal
import AVFoundation
import CoreGraphics
import CoreVideo
import UniformTypeIdentifiers
import ImageIO

let args = CommandLine.arguments
let res = FXMetalResources.shared
let custom = args.firstIndex(of: "--greeting").flatMap { $0 + 1 < args.count ? args[$0+1] : nil }
let launchModes: [FXMode] = [.gemini, .antigravity, .chatGPT]
let selected = (launchModes + [.hello]).filter { args.contains("--" + $0.assetPrefix) }
let modes = selected.isEmpty ? launchModes : selected
var layouts = [FXMode: GreetingLayout]()
for mode in modes {
    let example = mode == .chatGPT ? "你好，世界" : (mode == .antigravity ? "Welcome home" : GreetingText.original)
    let text = custom ?? (args.contains("--demo") ? example : GreetingText.original)
    layouts[mode] = GreetingLayout(text: text, mode: mode, classic: false, resources: res)
    if GreetingText.normalized(text) != GreetingText.original { precondition(layouts[mode] != nil) }
}
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

func makeTexture(_ w:Int, _ h:Int) -> MTLTexture {
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    desc.usage = [.renderTarget,.shaderRead]
    desc.storageMode = .shared
    return res.device.makeTexture(descriptor: desc)!
}

@discardableResult
func draw(_ target: MTLTexture, _ mode: FXMode, _ time: Float, hello: Bool = true,
          classic: Bool = false, dim: Float = 0) -> Double {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0,0,0,0)
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    let cmd = res.commandQueue.makeCommandBuffer()!
    let enc = cmd.makeRenderCommandEncoder(descriptor: pass)!
    let fx = (classic || mode == .hello)
        ? res.buildParticleBuffer(for: mode, seed: 0x4242_CAFE, greeting: layouts[mode]) : nil
    res.encodeFrame(encoder: enc, mode: mode, withHello: hello,
        resolution: SIMD2(Float(target.width),Float(target.height)),time: time,dimStrength: dim,
        scaleFactor: 2,particleBuffer: fx?.0,particleCount: fx?.1 ?? 0,classic: classic, greeting: hello ? layouts[mode] : nil)
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()
    precondition(cmd.status == .completed, "\(String(describing: cmd.error))")
    return (cmd.gpuEndTime - cmd.gpuStartTime)*1000
}

func savePNG(_ rgba:inout [UInt8], _ width:Int, _ height:Int, _ url:URL) {
    let ctx = CGContext(data:&rgba, width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                        space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    let dest = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,ctx.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(dest))
}

func thumbnails() {
    let w=1040,h=368
    let tex=makeTexture(1632,1408)
    for mode in modes where mode != .hello {
        for classic in [false,true] {
            let time:Float = classic ? (mode == .gemini ? 1.27 : 1.04) : (mode == .gemini ? 0.75 : 0.78)
            draw(tex,mode,time,hello:false,classic:classic)
            var buffer=[UInt8](repeating:0,count:w*h*4)
            tex.getBytes(&buffer,bytesPerRow:w*4,from:MTLRegionMake2D((tex.width-w)/2,(tex.height-h)/2,w,h),mipmapLevel:0)
            for y in 0..<h {
                for x in 0..<w {
                    let i=4*(y*w+x)
                    let fade=min(1,Float(min(x,w-1-x))/120,Float(min(y,h-1-y))/42)
                    let f=fade*fade*(3-2*fade)
                    let a = max(buffer[i+3],max(buffer[i+2],max(buffer[i+1],buffer[i])))
                    buffer.swapAt(i,i+2)
                    buffer[i+3]=a
                    for k in 0..<4 { buffer[i+k]=UInt8(Float(buffer[i+k])*f) }
                }
            }
            let file=mode.assetPrefix+(classic ? "_classic" : "_prism")+".png"
            savePNG(&buffer,w,h,root.appendingPathComponent("Assets/"+file))
        }
    }
}

func checkFrames() {
    let tex = makeTexture(900,600)
    var bytes = [UInt8](repeating: 0, count: tex.width*tex.height*4)
    for mode in modes where mode != .hello {
        for hello in [false,true] {
            let dur=mode.duration(withHello:hello)
            var last:Double=0
            var change:Double=0
            for i in 0...144 {
                let t=Float(i)*dur/144
                draw(tex,mode,t,hello:hello)
                tex.getBytes(&bytes,bytesPerRow:tex.width*4,from:MTLRegionMake2D(0,0,tex.width,tex.height),mipmapLevel:0)
                var sum=0
                for j in stride(from:0,to:bytes.count,by:4) {
                    let a=bytes[j+3]
                    precondition(bytes[j] <= a && bytes[j+1] <= a && bytes[j+2] <= a,"invalid premultiplication")
                    sum += Int(a)
                }
                if i==0 || i==144 { precondition(sum==0,"non-transparent boundary") }
                if i>12 && i<138 { precondition(sum>0,"frame missing") }
                let coverage=Double(sum)/(255*Double(tex.width*tex.height))
                change=max(change,abs(coverage-last))
                last=coverage
            }
            print(mode.assetPrefix,"withHello",hello,"verified 145 samples, max frame alpha change",change)
        }
    }
    let screen=makeTexture(3024,1964)
    for mode in modes {
        var times=[Double]()
        for i in 0..<60 { times.append(draw(screen,mode,0.4+Float(i)*0.024,dim:i%2==0 ? 0 : 0.28)) }
        times.sort()
        print(mode.assetPrefix,"GPU time in ms at 3024x1964 median",times[30],"p95",times[57])
    }
}

func preview(_ url: URL) throws {
    let w=1920,h=1080,fps:Int32=60
    let tex=makeTexture(w,1620)
    let writer=try AVAssetWriter(outputURL:url,fileType:.mp4)
    writer.shouldOptimizeForNetworkUse = true
    let settings:[String:Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey:w, AVVideoHeightKey:h,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey:14_000_000, AVVideoAllowFrameReorderingKey:false,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,
             AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,
             AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]]
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
    let attrs:[String:Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String:w,kCVPixelBufferHeightKey as String:h,kCVPixelBufferIOSurfacePropertiesKey as String: [:]]
    let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attrs)
    writer.add(input)
    precondition(writer.startWriting(),"\(String(describing:writer.error))")
    writer.startSession(atSourceTime:.zero)
    // A neutral demo backdrop. The renderer itself emits transparent premultiplied BGRA.
    var background = [UInt8](repeating:255,count:w*h*4)
    for y in 0..<h {
        for x in 0..<w {
            let u=Float(x-w/2)/Float(h),v=Float(y-h/2)/Float(h)
            let falloff=exp(-1.28*u*u-2.2*v*v)
            let cool=exp(-2.2*(u+0.54)*(u+0.54)-3.4*(v-0.21)*(v-0.21))
            let warm=exp(-2.4*(u-0.38)*(u-0.38)-5.0*(v+0.39)*(v+0.39))
            let k=4*(y*w+x)
            let grain=Float((x*71+y*173+x*y*27)%251)/251.0
            background[k]=UInt8(17+16*falloff+10*cool+12*warm+grain)
            background[k+1]=UInt8(9+8*falloff+9*cool+grain)
            background[k+2]=UInt8(6+6*falloff+8*warm+grain)
        }
    }
    let starts = modes.indices.map { index in
        modes.prefix(index).reduce(Float(0.10)) { $0 + $1.duration(withHello:true) + 0.24 }
    }
    let count = Int(ceil((starts.last! + modes.last!.duration(withHello:true) + 0.18) * Float(fps)))
    for i in 0..<count {
        autoreleasepool {
            let t=Float(i)/Float(fps)
            let idx = starts.lastIndex(where: { $0 <= t }) ?? 0
            let mode = modes[idx]
            let clock = t - starts[idx]
            let time=min(mode.duration(withHello:true),max(0,clock))
            draw(tex,mode,time)
            while !input.isReadyForMoreMediaData {
                precondition(writer.status == .writing, "\(String(describing:writer.error))")
                Thread.sleep(forTimeInterval:0.003)
            }
            var target:CVPixelBuffer?
            precondition(CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&target)==kCVReturnSuccess)
            let frame=target!
            CVPixelBufferLockBaseAddress(frame,[])
            let buffer=CVPixelBufferGetBaseAddress(frame)!
            let stride=CVPixelBufferGetBytesPerRow(frame)
            tex.getBytes(buffer,bytesPerRow:stride,from:MTLRegionMake2D(0,(tex.height-h)/2,w,h),mipmapLevel:0)
            for y in 0..<h {
                let p=buffer.advanced(by:y*stride).assumingMemoryBound(to:UInt8.self)
                for x in 0..<w {
                    let k=4*x,b=k+4*w*y
                    let a=255-Int(p[k+3])
                    for j in 0..<3 { p[k+j]=UInt8(clamping:Int(p[k+j])+(a*Int(background[b+j])+127)/255) }
                    p[k+3]=255
                }
            }
            CVPixelBufferUnlockBaseAddress(frame,[])
            precondition(adaptor.append(frame,withPresentationTime:CMTime(value:CMTimeValue(i),timescale:fps)),
                         "\(String(describing:writer.error))")
        }
    }
    input.markAsFinished()
    let done=DispatchSemaphore(value:0)
    writer.finishWriting { done.signal() }
    done.wait()
    precondition(writer.status == .completed,"\(String(describing:writer.error))")
    print("Finished \(count) frames: \(url.lastPathComponent)")
}

if args.contains("--thumbs") { thumbnails() }
if args.contains("--check") { checkFrames() }
if let i = args.firstIndex(of:"--movie") { try preview(URL(fileURLWithPath:args[i+1])) }
