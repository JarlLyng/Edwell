// Synthetic media for the "Slow Mornings" project: four clips, a still and a pad, drawn with Core Graphics
// and synthesised with AVFoundation. No people, no third-party footage, no one's own media, so every picture
// of the app may be published. See docs/screenshots.md.
//   swiftc -O media.swift -o media && ./media <out dir>
import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let W = 1920, H = 1080, FPS = 30
let space = CGColorSpace(name: CGColorSpace.sRGB)!

struct RNG { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) } }

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
    func c(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 255) }
    let r = c(a, 16) + (c(b, 16) - c(a, 16)) * t, g = c(a, 8) + (c(b, 8) - c(a, 8)) * t, bl = c(a, 0) + (c(b, 0) - c(a, 0)) * t
    return (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(bl)
}
func vertical(_ ctx: CGContext, _ stops: [(Double, UInt32)], from y0: Double, to y1: Double, extend: Bool = true) {
    let g = CGGradient(colorsSpace: space, colors: stops.map { rgb($0.1) } as CFArray, locations: stops.map { CGFloat($0.0) })!
    // CG's origin is bottom-left; y here is from the top.
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: Double(H) - y0), end: CGPoint(x: 0, y: Double(H) - y1),
                           options: extend ? [.drawsBeforeStartLocation, .drawsAfterEndLocation] : [])
}
func glow(_ ctx: CGContext, x: Double, y: Double, r: Double, _ color: UInt32, _ alpha: Double) {
    let g = CGGradient(colorsSpace: space, colors: [rgb(color, alpha), rgb(color, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: Double(H) - y), startRadius: 0, endCenter: CGPoint(x: x, y: Double(H) - y), endRadius: r, options: [])
}
/// A ridge line filled to the bottom: y(x) from the top.
func ridge(_ ctx: CGContext, _ color: UInt32, _ y: (Double) -> Double) {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 0, y: 0))
    for x in stride(from: 0.0, through: Double(W), by: 8) { p.addLine(to: CGPoint(x: x, y: Double(H) - y(x))) }
    p.addLine(to: CGPoint(x: Double(W), y: 0))
    p.closeSubpath()
    ctx.addPath(p); ctx.setFillColor(rgb(color)); ctx.fillPath()
}

// MARK: - The four clips

func dawnHills(_ ctx: CGContext, _ t: Double) {
    let rise = t / 9
    vertical(ctx, [(0, 0x2B2357), (0.38, 0x7A4E86), (0.62, 0xE59A7A), (0.8, 0xF5C38A), (1, 0xF7D9A4)], from: 0, to: 720)
    glow(ctx, x: 1180, y: 640 - rise * 60, r: 520, 0xFFE2B0, 0.55)
    glow(ctx, x: 1180, y: 640 - rise * 60, r: 70, 0xFFF4DE, 0.95)
    let layers: [(UInt32, Double, Double, Double, Double)] = [
        (0xA77FA6, 600, 38, 0.0021, 0.4), (0x83618E, 680, 52, 0.0016, 1.3), (0x5E4475, 770, 64, 0.0013, 2.2), (0x3B2A55, 870, 70, 0.0011, 3.1),
    ]
    for (i, l) in layers.enumerated() {
        let drift = t * Double(i + 1) * 3
        ridge(ctx, l.0) { x in l.1 + l.2 * sin((x + drift) * l.3 + l.4) + l.2 * 0.45 * sin((x - drift) * l.3 * 2.7 + l.4 * 2) }
    }
}

func openSea(_ ctx: CGContext, _ t: Double) {
    vertical(ctx, [(0, 0x3E7FC4), (0.6, 0x9CC9EA), (1, 0xE4F1F7)], from: 0, to: 560)
    glow(ctx, x: 1450, y: 300, r: 420, 0xFFFFFF, 0.35)
    ctx.saveGState()
    ctx.clip(to: CGRect(x: 0, y: 0, width: W, height: H - 560))
    vertical(ctx, [(0, 0x5C8FB0), (0.25, 0x2F6488), (1, 0x0F2E47)], from: 560, to: Double(H))
    ctx.restoreGState()
    // Rows of glints that move toward the viewer.
    var rng = RNG(s: 7)
    for row in 0..<70 {
        let depth = Double(row) / 70
        let y = 562 + pow(depth, 1.8) * 520
        let speed = 18 + depth * 60
        let n = 10 + Int(depth * 6)
        for k in 0..<n {
            let phase = rng.next()
            let x = (phase * Double(W) + t * speed * (k % 2 == 0 ? 1 : -1)).truncatingRemainder(dividingBy: Double(W) + 200) - 100
            let len = 30 + depth * 140 * rng.next()
            let a = 0.10 + 0.25 * (0.5 + 0.5 * sin(t * 2.2 + phase * 20))
            ctx.setFillColor(rgb(depth < 0.3 ? 0xDCEEF8 : 0xA9D2EA, a * (0.5 + depth)))
            ctx.fill(CGRect(x: x, y: Double(H) - y, width: len, height: 1.5 + depth * 3))
        }
    }
}

let bokeh: [(x: Double, y: Double, r: Double, c: UInt32, ph: Double)] = {
    var rng = RNG(s: 42)
    let colors: [UInt32] = [0xF2B65E, 0xE0607E, 0x5FB7C9, 0x7A8CF0, 0xC48BE8, 0xF6E3A0, 0x4FD1A5]
    return (0..<70).map { _ in (rng.next() * 2100 - 90, rng.next() * 1180 - 50, 20 + pow(rng.next(), 2) * 120, colors[Int(rng.next() * 7)], rng.next() * 6.28) }
}()

func cityLights(_ ctx: CGContext, _ t: Double) {
    vertical(ctx, [(0, 0x0D0F26), (1, 0x1B1236)], from: 0, to: Double(H))
    for b in bokeh {
        let x = b.x + sin(t * 0.35 + b.ph) * 30 + t * 6
        let y = b.y + cos(t * 0.3 + b.ph) * 18
        let a = 0.28 + 0.22 * sin(t * 0.9 + b.ph)
        let g = CGGradient(colorsSpace: space, colors: [rgb(b.c, a), rgb(b.c, a * 0.75), rgb(b.c, 0)] as CFArray, locations: [0, 0.82, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: Double(H) - y), startRadius: 0, endCenter: CGPoint(x: x, y: Double(H) - y), endRadius: b.r, options: [])
    }
}

let stars: [(Double, Double, Double)] = { var rng = RNG(s: 3); return (0..<260).map { _ in (rng.next() * Double(W), rng.next() * 700, rng.next()) } }()

func northernSky(_ ctx: CGContext, _ t: Double) {
    vertical(ctx, [(0, 0x050913), (0.6, 0x0B1A2E), (1, 0x10283A)], from: 0, to: 900)
    for s in stars {
        ctx.setFillColor(rgb(0xFFFFFF, 0.25 + 0.5 * s.2 * (0.6 + 0.4 * sin(t * 2 + s.2 * 30))))
        ctx.fill(CGRect(x: s.0, y: Double(H) - s.1, width: 2, height: 2))
    }
    // Curtains: tall soft strokes rising from two slow waves, brightest at the foot.
    let bands: [(Double, Double, Double, UInt32, UInt32)] = [(470, 80, 0.0022, 0x49F2B0, 0x3A7FD0), (560, 60, 0.0029, 0x7CF7C8, 0x8A62E0)]
    for (i, band) in bands.enumerated() {
        for x in stride(from: -20.0, through: Double(W) + 20, by: 2) {
            let wave = sin(x * band.2 + t * 0.55 + Double(i) * 2) + 0.4 * sin(x * band.2 * 2.3 - t * 0.8)
            let base = band.0 + band.1 * wave
            let height = 260 + 140 * (0.5 + 0.5 * sin(x * 0.005 + t * 0.7 + Double(i)))
            let a = 0.32 + 0.22 * sin(x * 0.013 + t * 1.3 + Double(i))
            let g = CGGradient(colorsSpace: space, colors: [rgb(band.3, a), rgb(band.3, a * 0.6), rgb(band.4, a * 0.25), rgb(band.4, 0)] as CFArray, locations: [0, 0.12, 0.5, 1])!
            ctx.saveGState()
            ctx.clip(to: CGRect(x: x, y: Double(H) - base - 6, width: 2.2, height: height + 6))
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: Double(H) - base - 6), end: CGPoint(x: 0, y: Double(H) - base + height), options: [])
            ctx.restoreGState()
        }
    }
    ridge(ctx, 0x07101A) { x in 900 + 40 * sin(x * 0.003 + 1) + 22 * sin(x * 0.011) }
}

func dunes(_ ctx: CGContext) {
    vertical(ctx, [(0, 0x7FB2E0), (0.55, 0xC9DCEB), (1, 0xF4E1C8)], from: 0, to: 600)
    glow(ctx, x: 1500, y: 260, r: 380, 0xFFFFFF, 0.4)
    let layers: [(UInt32, Double, Double, Double, Double)] = [(0xE9BE94, 560, 30, 0.002, 0.2), (0xE0A472, 640, 46, 0.0017, 1.1), (0xCF8A57, 740, 58, 0.0014, 2.4), (0xB46F42, 860, 64, 0.0012, 3.3)]
    for l in layers { ridge(ctx, l.0) { x in l.1 + l.2 * sin(x * l.3 + l.4) + l.2 * 0.5 * sin(x * l.3 * 2.4 + l.4) } }
}

// MARK: - Writers

func writeMovie(_ name: String, seconds: Double, draw: (CGContext, Double) -> Void) throws {
    let url = out.appendingPathComponent(name)
    try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 12_000_000],
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H,
    ])
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    let frames = Int(seconds * Double(FPS))
    for f in 0..<frames {
        while !input.isReadyForMoreMediaData { usleep(2000) }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
        let buffer = pb!
        CVPixelBufferLockBaseAddress(buffer, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: W, height: H, bitsPerComponent: 8,
                            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        draw(ctx, Double(f) / Double(FPS))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: CMTimeScale(FPS)))
    }
    input.markAsFinished()
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    done.wait()
    print("wrote \(name): \(writer.status == .completed ? "ok" : String(describing: writer.error))")
}

func writeStill(_ name: String, draw: (CGContext) -> Void) {
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(ctx)
    let url = out.appendingPathComponent(name) as CFURL
    let dest = CGImageDestinationCreateWithURL(url, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
    CGImageDestinationFinalize(dest)
    print("wrote \(name)")
}

/// A slow pad: three chords of soft sines with a slow swell, a little detune and an echo.
func writePad(_ name: String, seconds: Double) throws {
    let rate = 44100.0
    let url = out.appendingPathComponent(name)
    try? FileManager.default.removeItem(at: url)
    let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
    let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 128_000])
    let total = Int(seconds * rate)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total))!
    buffer.frameLength = AVAudioFrameCount(total)
    let chords: [[Double]] = [[146.83, 220.0, 277.18, 329.63], [123.47, 185.0, 246.94, 293.66], [130.81, 196.0, 261.63, 311.13], [110.0, 164.81, 220.0, 277.18]]
    let L = buffer.floatChannelData![0], R = buffer.floatChannelData![1]
    let chordLength = seconds / Double(chords.count)
    for i in 0..<total {
        let t = Double(i) / rate
        let c = min(Int(t / chordLength), chords.count - 1)
        let local = t - Double(c) * chordLength
        let env = min(1, local / 2.5) * min(1, (chordLength - local) / 2.5 + 0.15)
        var l = 0.0, r = 0.0
        for (k, f) in chords[c].enumerated() {
            let wob = 1 + 0.002 * sin(t * 0.3 + Double(k))
            l += sin(2 * .pi * f * wob * t) * (0.5 + 0.5 * sin(t * 0.4 + Double(k)))
            r += sin(2 * .pi * f * 1.003 * t + Double(k)) * (0.5 + 0.5 * cos(t * 0.37 + Double(k)))
        }
        let swell = 0.75 + 0.25 * sin(t * 0.8)
        L[i] = Float(l * env * swell * 0.2)
        R[i] = Float(r * env * swell * 0.2)
    }
    // A soft echo.
    let d = Int(0.42 * rate)
    for i in d..<total { L[i] += R[i - d] * 0.3; R[i] += L[i - d] * 0.3 }
    try file.write(from: buffer)
    print("wrote \(name)")
}

try writeMovie("Dawn Hills.mov", seconds: 9, draw: dawnHills)
try writeMovie("Open Sea.mov", seconds: 9, draw: openSea)
try writeMovie("City Lights.mov", seconds: 9, draw: cityLights)
try writeMovie("Northern Sky.mov", seconds: 10, draw: northernSky)
writeStill("Dunes.jpg", draw: dunes)
try writePad("Slow Pad.m4a", seconds: 36)
