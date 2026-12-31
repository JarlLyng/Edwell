// Turns the captured window movie into a loop for the site, and pulls single frames out of it, with
// AVFoundation alone, so ffmpeg isn't needed. See docs/screenshots.md.
//   encode <in.mov> <out.mp4> <width> <bitrate> <start> <end> [crossfade seconds]
//   frames <in.mov> <out dir> <width> <t1,t2,...>
import AVFoundation
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let ci = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

/// Every frame of the source with its time, one at a time.
final class Source {
    let reader: AVAssetReader
    let output: AVAssetReaderTrackOutput
    let size: CGSize
    var current: (t: Double, image: CIImage)?
    var next: (t: Double, image: CIImage)?

    init(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        size = try await track.load(.naturalSize)
        reader = try AVAssetReader(asset: asset)
        output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        output.alwaysCopiesSampleData = true
        reader.add(output)
        reader.startReading()
        next = read()
    }

    private func read() -> (Double, CIImage)? {
        guard let sample = output.copyNextSampleBuffer(), let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
        // Copy the pixels out, so the reader's buffer pool doesn't run dry.
        let image = CIImage(cvPixelBuffer: buffer)
        let copy = ci.createCGImage(image, from: image.extent, format: .BGRA8, colorSpace: srgb)!
        return (CMSampleBufferGetPresentationTimeStamp(sample).seconds, CIImage(cgImage: copy))
    }

    /// The frame on screen at `t`: the latest one that started at or before it.
    func frame(at t: Double) -> CIImage? {
        while let n = next, n.t <= t + 0.0001 {
            current = n
            next = read()
        }
        return (current ?? next)?.image
    }
}

func scaled(_ image: CIImage, width: Int) -> CIImage {
    let s = Double(width) / image.extent.width
    let f = CIFilter(name: "CILanczosScaleTransform")!
    f.setValue(image, forKey: kCIInputImageKey)
    f.setValue(s, forKey: kCIInputScaleKey)
    f.setValue(1.0, forKey: kCIInputAspectRatioKey)
    return f.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: width, height: Int((image.extent.height * s).rounded())))
}

func writePNG(_ image: CIImage, _ url: URL) {
    let cg = ci.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: srgb)!
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
}

func encode() async throws {
    let input = URL(fileURLWithPath: args[2]), outURL = URL(fileURLWithPath: args[3])
    let width = Int(args[4])!, bitrate = Int(args[5])!, start = Double(args[6])!, end = Double(args[7])!
    let crossfade = args.count > 8 ? Double(args[8])! : 0
    let src = try await Source(input)
    let height = Int((src.size.height * Double(width) / src.size.width / 2).rounded()) * 2
    try? FileManager.default.removeItem(at: outURL)
    let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    let vin = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoMaxKeyFrameIntervalKey: 60,
                                          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
    ])
    vin.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vin, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
    ])
    writer.add(vin)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    let fps = 30.0
    let count = Int(((end - start) * fps).rounded())
    var first: CIImage?
    for k in 0..<count {
        let t = start + Double(k) / fps
        guard var image = src.frame(at: t) else { break }
        image = scaled(image, width: width)
        if first == nil { first = image }
        // The last stretch dissolves into the first frame, so the loop comes round without a jump.
        let remaining = Double(count - 1 - k) / fps
        if crossfade > 0, remaining < crossfade, let first {
            let p = 1 - remaining / crossfade
            let eased = p * p * (3 - 2 * p)
            let f = CIFilter(name: "CIDissolveTransition")!
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(first, forKey: kCIInputTargetImageKey)
            f.setValue(eased, forKey: kCIInputTimeKey)
            image = f.outputImage!.cropped(to: image.extent)
        }
        while !vin.isReadyForMoreMediaData { usleep(1000) }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
        ci.render(image, to: pb!, bounds: image.extent, colorSpace: srgb)
        adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: 30))
    }
    vin.markAsFinished()
    await writer.finishWriting()
    let bytes = (try? FileManager.default.attributesOfItem(atPath: outURL.path)[.size] as? Int) ?? 0
    print("\(outURL.lastPathComponent): \(width)x\(height), \(count) frames, \(bytes / 1024) KB, \(writer.status == .completed ? "ok" : String(describing: writer.error))")
}

func frames() async throws {
    let input = URL(fileURLWithPath: args[2]), dir = URL(fileURLWithPath: args[3])
    let width = Int(args[4])!
    let times = args[5].split(separator: ",").map { Double($0)! }.sorted()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let src = try await Source(input)
    for t in times {
        guard let image = src.frame(at: t) else { break }
        let name = String(format: "f-%06.2f.png", t)
        writePNG(width > 0 ? scaled(image, width: width) : image, dir.appendingPathComponent(name))
        print(name)
    }
}

let sem = DispatchSemaphore(value: 0)
Task {
    do {
        switch args[1] {
        case "encode": try await encode()
        case "frames": try await frames()
        default: print("encode | frames")
        }
    } catch { print("error: \(error)") }
    sem.signal()
}
sem.wait()
