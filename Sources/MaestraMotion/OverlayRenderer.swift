import AVFoundation
import CoreGraphics
import CoreImage
import CoreText
import Foundation

public struct OverlayStyle: Equatable, Sendable {
    /// The conductor's dominant (usually baton) hand.
    public var dominant: Side = .right
    /// Seconds of motion shown behind each hand.
    public var trailDuration = 1.5
    public var showsDominant = true
    public var showsNonDominant = true
    public var showsBeats = true
    public var showsLegend = true
    /// Off until chosen: it covers the conductor.
    public var showsPosture = false

    // Overlay colours from the project brief: electric blue and purple.
    static let dominantColour = CGColor(srgbRed: 0.10, green: 0.62, blue: 1.0, alpha: 1)
    static let nonDominantColour = CGColor(srgbRed: 0.72, green: 0.36, blue: 1.0, alpha: 1)

    // Ictus colour from the brief: yellow.
    static let beatColour = CGColor(srgbRed: 1.0, green: 0.90, blue: 0.15, alpha: 1)

    // Posture colour from the brief: green.
    static let postureColour = CGColor(srgbRed: 0.20, green: 0.78, blue: 0.48, alpha: 1)

    public init(dominant: Side = .right, trailDuration: Double = 1.5) {
        self.dominant = dominant
        self.trailDuration = trailDuration
    }
}

/// Draws hand trails over the original video, keeping its audio.
public struct OverlayRenderer: Sendable {
    let track: MotionTrack
    let style: OverlayStyle
    let beats: [Beat]

    public init(track: MotionTrack, style: OverlayStyle = .init(), beats: [Beat] = []) {
        self.beats = beats
        self.track = track
        self.style = style
    }

    public func export(video: URL, to destination: URL) async throws {
        let asset = AVURLAsset(url: video)
        let composition = try await AVVideoComposition.videoComposition(with: asset) { request in
            let extent = request.sourceImage.extent
            guard let overlay = image(at: request.compositionTime.seconds, size: extent.size) else {
                request.finish(with: request.sourceImage, context: nil)
                return
            }
            let placed = CIImage(cgImage: overlay)
                .transformed(by: .init(translationX: extent.origin.x, y: extent.origin.y))
            request.finish(with: placed.composited(over: request.sourceImage), context: nil)
        }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw MotionError.exportFailed("no compatible export preset")
        }
        session.videoComposition = composition
        session.outputURL = destination
        session.outputFileType = .mp4
        await session.export()
        guard session.status == .completed else {
            throw MotionError.exportFailed(session.error?.localizedDescription ?? "unknown error")
        }
    }

    /// A transparent overlay for one moment in time.
    func image(at time: Double, size: CGSize) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        draw(at: time, size: size, in: context)
        return context.makeImage()
    }

    /// Draws one moment into a context whose origin is bottom-left. Used for exports and for live playback.
    public func draw(at time: Double, size: CGSize, in context: CGContext) {
        let unit = min(size.width, size.height) / 1080
        if style.showsPosture { drawPosture(at: time, size: size, unit: unit, in: context) }
        for side in [style.dominant.opposite, style.dominant] where shows(side) {
            draw(track.trajectory(side), at: time, colour: colour(side), size: size, unit: unit, in: context)
        }
        if style.showsBeats { drawBeats(at: time, size: size, unit: unit, in: context) }
        if style.showsLegend { drawLegend(size: size, unit: unit, in: context) }
    }

    private func shows(_ side: Side) -> Bool { side == style.dominant ? style.showsDominant : style.showsNonDominant }

    private func colour(_ side: Side) -> CGColor {
        side == style.dominant ? OverlayStyle.dominantColour : OverlayStyle.nonDominantColour
    }

    private func draw(_ hand: HandTrajectory, at time: Double, colour: CGColor, size: CGSize, unit: Double, in context: CGContext) {
        func place(_ p: TrajectoryPoint) -> CGPoint { CGPoint(x: p.x * size.width, y: (1 - p.y) * size.height) }
        context.setLineCap(.butt) // round caps overlap and look beaded when translucent
        for segment in hand.segments {
            let visible = Self.points(of: segment, from: time - style.trailDuration, through: time + 0.001)
            for (a, b) in zip(visible, visible.dropFirst()) {
                let freshness = 1 - (time - b.time) / style.trailDuration
                context.setStrokeColor(colour.copy(alpha: 0.15 + 0.85 * max(0, freshness))!)
                context.setLineWidth((4 + 7 * freshness) * unit)
                context.move(to: place(a))
                context.addLine(to: place(b))
                context.strokePath()
            }
            // Mark the hand only while it is genuinely being tracked.
            if let head = visible.last, time - head.time <= 0.05 {
                let c = place(head), r = 13 * unit
                let dot = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
                context.setFillColor(colour)
                context.fillEllipse(in: dot)
                context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95))
                context.setLineWidth(3 * unit)
                context.strokeEllipse(in: dot)
            }
        }
    }

    /// Lines across the shoulders and hips, one joining their middles, and a dot on the nose.
    private func drawPosture(at time: Double, size: CGSize, unit: Double, in context: CGContext) {
        var low = 0, high = track.frames.count
        while low < high {
            let middle = (low + high) / 2
            if track.frames[middle].time > time + 0.001 { high = middle } else { low = middle + 1 }
        }
        guard low > 0, time - track.frames[low - 1].time <= 0.05, let body = track.frames[low - 1].body else { return }
        func place(_ p: TrackedPoint?) -> CGPoint? {
            guard let p, p.confidence >= 0.3 else { return nil }
            return CGPoint(x: p.x * size.width, y: (1 - p.y) * size.height)
        }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var lines: [(CGPoint, CGPoint)] = [], dots: [CGPoint] = []
        var shoulders: CGPoint?
        if let l = place(body.leftShoulder), let r = place(body.rightShoulder) {
            lines.append((l, r))
            dots += [l, r]
            shoulders = middle(l, r)
        }
        if let l = place(body.leftHip), let r = place(body.rightHip) {
            lines.append((l, r))
            dots += [l, r]
            if let shoulders { lines.append((shoulders, middle(l, r))) }
        }
        if let nose = place(body.nose) { dots.append(nose) }
        context.setLineCap(.round)
        context.setStrokeColor(OverlayStyle.postureColour)
        context.setLineWidth(5 * unit)
        for line in lines {
            context.move(to: line.0)
            context.addLine(to: line.1)
        }
        context.strokePath()
        context.setFillColor(OverlayStyle.postureColour)
        for dot in dots {
            let r = 9 * unit
            context.fillEllipse(in: CGRect(x: dot.x - r, y: dot.y - r, width: 2 * r, height: 2 * r))
        }
    }

    /// Each beat appears as it happens, large at first, then fades with the trail.
    private func drawBeats(at time: Double, size: CGSize, unit: Double, in context: CGContext) {
        for beat in beats where beat.time <= time && time - beat.time < style.trailDuration {
            let age = time - beat.time
            let r = (12 + 16 * max(0, 1 - age / 0.2)) * unit
            let c = CGPoint(x: beat.x * size.width, y: (1 - beat.y) * size.height)
            let dot = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
            let alpha = 1 - 0.8 * age / style.trailDuration
            context.setFillColor(OverlayStyle.beatColour.copy(alpha: alpha)!)
            context.fillEllipse(in: dot)
            context.setStrokeColor(CGColor(srgbRed: 0.04, green: 0.07, blue: 0.15, alpha: alpha))
            context.setLineWidth(3 * unit)
            context.strokeEllipse(in: dot)
        }
    }

    /// Binary search: live playback calls this for every screen refresh, and long videos have many points.
    private static func points(of segment: [TrajectoryPoint], from start: Double, through end: Double) -> ArraySlice<TrajectoryPoint> {
        func firstIndex(where past: (Double) -> Bool) -> Int {
            var low = 0, high = segment.count
            while low < high {
                let middle = (low + high) / 2
                if past(segment[middle].time) { high = middle } else { low = middle + 1 }
            }
            return low
        }
        return segment[firstIndex { $0 >= start }..<firstIndex { $0 > end }]
    }

    private func drawLegend(size: CGSize, unit: Double, in context: CGContext) {
        var rows = [style.dominant, style.dominant.opposite].filter(shows).map { side in
            (colour(side), "\(side == style.dominant ? "Dominant" : "Non-dominant") hand (\(side.rawValue))")
        }
        if style.showsBeats && !beats.isEmpty { rows.append((OverlayStyle.beatColour, "Beat (estimated)")) }
        if style.showsPosture && track.frames.contains(where: { $0.body != nil }) { rows.append((OverlayStyle.postureColour, "Posture")) }
        guard !rows.isEmpty else { return }
        let margin = 32 * unit, rowHeight = 42 * unit
        let panel = CGRect(x: margin, y: margin, width: 410 * unit, height: rowHeight * Double(rows.count) + 24 * unit)
        context.setFillColor(CGColor(srgbRed: 9 / 255, green: 19 / 255, blue: 38 / 255, alpha: 0.9))
        context.addPath(CGPath(roundedRect: panel, cornerWidth: 16 * unit, cornerHeight: 16 * unit, transform: nil))
        context.fillPath()
        let font = CTFontCreateUIFontForLanguage(.system, 26 * unit, nil)!
        for (i, row) in rows.enumerated() {
            let y = panel.maxY - 12 * unit - rowHeight * (Double(i) + 0.5)
            context.setFillColor(row.0)
            context.fillEllipse(in: CGRect(x: panel.minX + 20 * unit, y: y - 9 * unit, width: 18 * unit, height: 18 * unit))
            let text = NSAttributedString(string: row.1, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.96, green: 0.97, blue: 0.98, alpha: 1),
            ])
            context.textPosition = CGPoint(x: panel.minX + 54 * unit, y: y - 9 * unit)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
    }
}
