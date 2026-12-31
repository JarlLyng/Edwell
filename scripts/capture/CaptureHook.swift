import AVFoundation
import AppKit
import ObjectiveC
import ScreenCaptureKit

// NOT PART OF THE APP. capture.sh copies this file into a scratch copy of the sources, where it drives the
// editor for the site's and the App Store's pictures. See docs/screenshots.md.
//   EDDIE_CAPTURE=<out dir> EDDIE_MEDIA=<media dir> [EDDIE_W=1100 EDDIE_H=740 EDDIE_APPEARANCE=light EDDIE_SKIP_HERO=1]
// Builds the "Slow Mornings" project from the synthetic media, shoots the hero loop frame by frame from
// the window (split, a title dragged onto the picture, 16:9 to 9:16), then the stills and the four formats.
// Frame by frame, with window screenshots: a live SCStream recording puts macOS's purple "being recorded"
// pill where the traffic lights are.
@available(macOS 15.0, *) @MainActor
final class CaptureHook: NSObject {
    static var shared: CaptureHook?
    static var env: [String: String] { ProcessInfo.processInfo.environment }

    /// Draws every window as the active one without taking focus from the desktop.
    nonisolated static func installActive() {
        func always(_ cls: AnyClass, _ sel: Selector) {
            let block: @convention(block) (AnyObject) -> Bool = { _ in true }
            method_setImplementation(class_getInstanceMethod(cls, sel)!, imp_implementationWithBlock(block))
        }
        always(NSWindow.self, #selector(getter: NSWindow.isKeyWindow))
        always(NSWindow.self, #selector(getter: NSWindow.isMainWindow))
        always(NSApplication.self, #selector(getter: NSApplication.isActive))
    }

    let dir: URL
    weak var delegate: AppDelegate?
    private var log = ""
    private var filter: SCContentFilter?
    private var config: SCStreamConfiguration?
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var frameCount = 0

    init(dir: String, delegate: AppDelegate) {
        self.dir = URL(fileURLWithPath: dir)
        self.delegate = delegate
        try? FileManager.default.createDirectory(at: self.dir, withIntermediateDirectories: true)
    }

    func say(_ s: String) {
        print(s)
        log += s + "\n"
        try? log.write(to: dir.appendingPathComponent("log.txt"), atomically: true, encoding: .utf8)
    }

    func wait(_ s: Double) async { try? await Task.sleep(for: .milliseconds(Int(s * 1000))) }

    /// Tells AppKit the window became key and main and the app active, so the title bar redraws with
    /// the swizzled answers.
    func nudgeActive(_ window: NSWindow) {
        window.makeKey()
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        NotificationCenter.default.post(name: NSWindow.didBecomeMainNotification, object: window)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(b)?.needsDisplay = true
            window.standardWindowButton(b)?.superview?.needsDisplay = true
        }
        window.contentView?.superview?.needsDisplay = true
    }

    func run() async {
        var editor: Editor?
        for _ in 0..<100 {
            if let e = delegate?.editor, NSApp.windows.contains(where: { $0.isVisible }) { editor = e; break }
            await wait(0.1)
        }
        guard let editor, let window = NSApp.windows.first(where: { $0.isVisible }) else { say("no editor or window"); exit(1) }
        NSApp.appearance = NSAppearance(named: Self.env["EDDIE_APPEARANCE"] == "light" ? .aqua : .darkAqua)
        editor.player.isMuted = true
        let w = Double(Self.env["EDDIE_W"] ?? "1100")!, h = Double(Self.env["EDDIE_H"] ?? "740")!
        window.setFrame(NSRect(x: 80, y: 80, width: w, height: h), display: true)
        nudgeActive(window)

        // The project.
        let media = URL(fileURLWithPath: Self.env["EDDIE_MEDIA"]!)
        var items: [MediaItem] = []
        for name in ["Dawn Hills.mov", "Open Sea.mov", "Dunes.jpg", "City Lights.mov", "Northern Sky.mov", "Slow Pad.m4a"] {
            if let item = await MediaLoader.load(media.appendingPathComponent(name)) { items.append(item) } else { say("couldn't load \(name)") }
        }
        let transitions: [String: Transition] = [
            "Open Sea.mov": Transition(kind: .crossDissolve, duration: 1),
            "Dunes.jpg": Transition(kind: .pushLeft, duration: 0.8),
            "City Lights.mov": Transition(kind: .dipToBlack, duration: 1),
            "Northern Sky.mov": Transition(kind: .crossDissolve, duration: 1),
        ]
        var project = Project()
        project.aspect = .landscape
        project.titleTracks = 2
        project.visualTracks = 2
        project.audioTracks = 2
        project.media = items
        var t = 0.0
        for item in items where item.kind != .audio {
            let d = item.kind == .image ? 5 : item.duration
            var clip = Clip(kind: item.kind == .image ? .image : .video, track: 0, start: t, duration: d, mediaID: item.id)
            clip.transitionIn = transitions[item.url.lastPathComponent]
            project.clips.append(clip)
            t += d
        }
        Editor.packMain(&project)
        let end = project.duration
        if let pad = items.first(where: { $0.kind == .audio }) {
            project.clips.append(Clip(kind: .audio, track: 0, start: 0, duration: min(pad.duration, end), mediaID: pad.id, volume: 0.8, fadeIn: 1, fadeOut: 2))
        }
        project.clips.append(Clip(kind: .title, track: 0, start: end - 7, duration: 4, fadeIn: 0.25, fadeOut: 0.25,
                                  title: TitleStyle(text: "After Dark", fontFamily: BundledFonts.outfit, weight: 600, size: 130, x: 0.5, y: 0.5)))
        let heroURL = dir.appendingPathComponent("hero/Slow Mornings.edwell")
        try? FileManager.default.createDirectory(at: heroURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(project).write(to: heroURL)
        // The stills' copy has the opening title in place, as the loop leaves it.
        var stillsProject = project
        stillsProject.clips.append(Clip(kind: .title, track: 0, start: 0.6, duration: 4.4, fadeIn: 0.25, fadeOut: 0.25,
                                 title: TitleStyle(text: "Slow Mornings", fontFamily: BundledFonts.outfit, weight: 600, size: 150, x: 0.5, y: 0.44)))
        let stillsURL = dir.appendingPathComponent("stills/Slow Mornings.edwell")
        try? FileManager.default.createDirectory(at: stillsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(stillsProject).write(to: stillsURL)

        do {
            let content = try await SCShareableContent.currentProcess
            guard let shared = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else { throw CocoaError(.featureUnsupported) }
            let filter = SCContentFilter(desktopIndependentWindow: shared)
            let config = SCStreamConfiguration()
            config.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
            config.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
            config.showsCursor = false
            self.filter = filter
            self.config = config
        } catch { say("shareable content: \(error)"); exit(1) }

        if Self.env["EDDIE_SKIP_HERO"] == nil {
            await hero(editor, window, heroURL)
        }
        await stills(editor, window, stillsURL)
        say("done")
        NSApp.terminate(nil)
    }

    // MARK: - Frames

    func grab() async -> CGImage? {
        guard let filter, let config else { return nil }
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// Waits until the preview shows the project as it is now, at the playhead.
    func settle(_ editor: Editor) async {
        await editor.previewReady()
        await editor.player.seek(to: CMTime(seconds: editor.currentTime, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        await wait(0.06)
    }

    func startMovie(_ url: URL) throws {
        guard let config else { return }
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.proRes422, AVVideoWidthKey: config.width, AVVideoHeightKey: config.height,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: config.width, kCVPixelBufferHeightKey as String: config.height,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        self.writer = writer; self.input = input; self.adaptor = adaptor; frameCount = 0
    }

    func append(_ image: CGImage, times: Int = 1) async {
        guard let input, let adaptor, let pool = adaptor.pixelBufferPool else { return }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let buffer = pb else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer),
                            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        for _ in 0..<times {
            while !input.isReadyForMoreMediaData { await wait(0.005) }
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frameCount), timescale: 30))
            frameCount += 1
        }
    }

    /// The window as it is now, held for `frames` frames.
    func hold(_ editor: Editor, _ frames: Int) async {
        await settle(editor)
        if let image = await grab() { await append(image, times: frames) }
    }

    /// One frame per step, each after `step(i)`.
    func each(_ editor: Editor, _ frames: Int, _ step: (Int) -> Void) async {
        for i in 0..<frames {
            step(i)
            await settle(editor)
            if let image = await grab() { await append(image) }
        }
    }

    // MARK: - The hero loop

    func hero(_ editor: Editor, _ window: NSWindow, _ projectURL: URL) async {
        editor.open(projectURL)
        editor.pps = 60
        editor.seek(0.4)
        await editor.previewReady()
        await wait(3)
        nudgeActive(window)
        await wait(0.5)
        let dawn = editor.project.clips.first { $0.kind == .video }!.id
        do { try startMovie(dir.appendingPathComponent("hero-frames.mov")) } catch { say("movie: \(error)"); return }

        await hold(editor, 15)
        // Playback, as the playhead runs.
        await each(editor, 45) { i in editor.seek(0.4 + Double(i + 1) / 30) }
        await hold(editor, 10)
        editor.selection = dawn
        await hold(editor, 18)
        editor.splitAtPlayhead()
        await hold(editor, 28)

        editor.addTitle()
        guard let title = editor.selection else { say("no title"); return }
        editor.updateClip(title) { clip in
            clip.title?.fontFamily = BundledFonts.outfit
            clip.title?.weight = 600
            clip.title?.size = 150
        }
        let at = editor.currentTime
        await hold(editor, 6)
        // Into the title, past its fade-in, a frame at a time as with the arrow key.
        await each(editor, 12) { i in editor.seek(at + Double(i + 1) / 30) }
        await hold(editor, 10)
        let text = "Slow Mornings"
        await each(editor, text.count + 1) { i in
            editor.updateClip(title, coalesce: "type") { $0.title?.text = String(text.prefix(i)) }
        }
        await hold(editor, 10)
        editor.beginInteraction()
        await each(editor, 22) { k in
            let p = Double(k + 1) / 22
            let eased = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2
            editor.interact(livePreview: true) { project in
                if let i = project.clips.firstIndex(where: { $0.id == title }) { project.clips[i].title?.y = 0.8 - 0.36 * eased }
            }
        }
        editor.endInteraction()
        await hold(editor, 22)
        editor.edit { $0.aspect = .portrait }
        await hold(editor, 32)
        let from = editor.currentTime
        await each(editor, 54) { i in editor.seek(from + Double(i + 1) / 30) }
        await hold(editor, 18)

        input?.markAsFinished()
        await writer?.finishWriting()
        say("hero: \(frameCount) frames, \(writer?.status == .completed ? "ok" : String(describing: writer?.error))")
    }

    // MARK: - Stills

    func stills(_ editor: Editor, _ window: NSWindow, _ projectURL: URL) async {
        editor.open(projectURL)
        editor.pps = 60
        let title = editor.project.clips.first { $0.title?.text == "Slow Mornings" }!
        await editor.previewReady()

        // The four formats, rendered by the compositor at the project's size. Rebuilding for each
        // format marks the project edited; it is opened again afterwards.
        for (aspect, name) in [(AspectRatio.landscape, "16x9"), (.portrait, "9x16"), (.square, "1x1"), (.vertical45, "4x5")] {
            editor.edit { $0.aspect = aspect }
            await editor.previewReady()
            await renderFrame(editor, at: 2.6, to: dir.appendingPathComponent("format-\(name).png"))
        }
        editor.open(projectURL)
        await editor.previewReady()

        // The whole timeline, zoomed to fit, Open Sea selected with its dissolve.
        let sea = editor.project.clips.first { $0.kind == .video && editor.project.media($0.mediaID)?.url.lastPathComponent == "Open Sea.mov" }!
        editor.selection = sea.id
        editor.inspectorTab = .transitions
        editor.zoomToFitRequest += 1
        editor.seek(6.2)
        await wait(2.5)
        await shoot(editor, window, "window-timeline-fit")

        editor.pps = 60
        await wait(1)
        await shoot(editor, window, "window-timeline")

        // The title on the picture, with the Text tool.
        editor.selection = title.id
        editor.inspectorTab = .text
        editor.seek(2.6)
        await wait(2)
        await shoot(editor, window, "window-title")

        // The project view, nothing selected.
        editor.selection = nil
        await wait(1.5)
        await shoot(editor, window, "window-project")
    }

    func shoot(_ editor: Editor, _ window: NSWindow, _ name: String) async {
        nudgeActive(window)
        await settle(editor)
        await wait(0.3)
        guard let image = await grab() else { say("no still \(name)"); return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
        say("still \(name)")
    }

    func renderFrame(_ editor: Editor, at time: Double, to url: URL) async {
        guard let item = editor.player.currentItem else { say("no item"); return }
        let generator = AVAssetImageGenerator(asset: item.asset)
        generator.videoComposition = item.videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        do {
            let (image, _) = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600))
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
            say("frame \(url.lastPathComponent) \(image.width)x\(image.height)")
        } catch { say("frame \(url.lastPathComponent): \(error)") }
    }
}
