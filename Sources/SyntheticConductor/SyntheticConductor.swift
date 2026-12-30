import AVFoundation
import CoreGraphics
import CoreText
import Foundation

/// SIMULATED DATA. A drawn figure conducting 4/4 with exactly known wrist positions, so tracking
/// error can be measured. It says nothing about how well tracking works on a real person.
public struct SyntheticConductor {
    public let size = CGSize(width: 1280, height: 720)
    public let framesPerSecond: Int32 = 30
    public let tempo: Double
    public let duration: Double
    /// Stores the picture upside down with a rotation flag, as an iPhone does when held the other way round.
    public let storedUpsideDown: Bool

    public init(tempo: Double = 90, duration: Double = 6, storedUpsideDown: Bool = false) {
        self.storedUpsideDown = storedUpsideDown
        self.tempo = tempo
        self.duration = duration
    }

    static let neck = CGPoint(x: 640, y: 205)
    static let rightShoulder = CGPoint(x: 568, y: 238)
    static let leftShoulder = CGPoint(x: 712, y: 238)
    public static let shoulderWidth = 144.0

    /// True wrist positions in pixels, origin top-left. The figure faces the camera,
    /// so its right hand is on the left of the picture.
    public func wrists(at time: Double) -> (left: CGPoint, right: CGPoint) {
        // Beat points of a conventional four pattern: down, in, out, up.
        let ictus = [CGPoint(x: 530, y: 385), CGPoint(x: 590, y: 365), CGPoint(x: 445, y: 360), CGPoint(x: 515, y: 335)]
        let beat = time * tempo / 60
        let index = Int(beat.rounded(.down)), phase = beat - beat.rounded(.down)
        let a = ictus[index % 4], b = ictus[(index + 1) % 4]
        let ease = phase * phase * (3 - 2 * phase)
        let lift = (index % 4 == 3 ? 150.0 : 75.0) * sin(.pi * phase)
        let right = CGPoint(x: a.x + (b.x - a.x) * ease, y: a.y + (b.y - a.y) * ease - lift)
        // An independent, slow phrase shape in the other hand.
        let slow = 2 * Double.pi * time / 4
        return (CGPoint(x: 800 + 35 * sin(slow), y: 330 - 65 * cos(slow)), right)
    }

    public func write(to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
        ])
        if storedUpsideDown {
            input.transform = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: size.width, ty: size.height)
        }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<Int(duration * Double(framesPerSecond)) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            guard let buffer else { throw CocoaError(.fileWriteUnknown) }
            CVPixelBufferLockBaseAddress(buffer, [])
            let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            if storedUpsideDown {
                context.translateBy(x: size.width, y: size.height)
                context.rotate(by: .pi)
            }
            draw(at: Double(frame) / Double(framesPerSecond), in: context)
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: framesPerSecond)) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }

    private func draw(at time: Double, in c: CGContext) {
        func rgb(_ r: Double, _ g: Double, _ b: Double) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        let skin = rgb(0.82, 0.62, 0.50), shade = rgb(0.72, 0.52, 0.41), hair = rgb(0.22, 0.14, 0.10)
        let shirt = rgb(0.12, 0.13, 0.17), sleeve = rgb(0.17, 0.18, 0.23), trousers = rgb(0.24, 0.24, 0.28)

        c.setFillColor(rgb(0.80, 0.79, 0.76)); c.fill(CGRect(origin: .zero, size: size))
        c.translateBy(x: 0, y: size.height); c.scaleBy(x: 1, y: -1)
        c.setFillColor(rgb(0.60, 0.52, 0.44)); c.fill(CGRect(x: 0, y: 650, width: size.width, height: 70))

        func line(_ points: [CGPoint], _ width: Double, _ colour: CGColor) {
            c.setStrokeColor(colour); c.setLineWidth(width); c.setLineCap(.round); c.setLineJoin(.round)
            c.addLines(between: points); c.strokePath()
        }
        func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ colour: CGColor) {
            c.setFillColor(colour); c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
        }
        // Legs
        line([CGPoint(x: 605, y: 460), CGPoint(x: 600, y: 580), CGPoint(x: 598, y: 685)], 52, trousers)
        line([CGPoint(x: 675, y: 460), CGPoint(x: 680, y: 580), CGPoint(x: 682, y: 685)], 52, trousers)
        oval(594, 700, 28, 12, hair); oval(686, 700, 28, 12, hair)
        // Torso
        c.setFillColor(shirt)
        c.addLines(between: [CGPoint(x: 600, y: 212), CGPoint(x: 680, y: 212), CGPoint(x: 732, y: 235), CGPoint(x: 712, y: 350),
                             CGPoint(x: 704, y: 480), CGPoint(x: 576, y: 480), CGPoint(x: 568, y: 350), CGPoint(x: 548, y: 235)])
        c.fillPath()
        // Neck and head
        line([CGPoint(x: 640, y: 175), CGPoint(x: 640, y: 212)], 36, shade)
        oval(640, 128, 47, 58, hair); oval(640, 138, 39, 49, skin)
        oval(601, 140, 7, 12, shade); oval(679, 140, 7, 12, shade)
        for x in [625.0, 655.0] {
            oval(x, 134, 7, 4.5, rgb(0.97, 0.97, 0.97)); oval(x, 134, 3.5, 3.5, rgb(0.15, 0.10, 0.08))
            line([CGPoint(x: x - 8, y: 123), CGPoint(x: x + 8, y: 123)], 3, hair)
        }
        line([CGPoint(x: 640, y: 138), CGPoint(x: 636, y: 153), CGPoint(x: 643, y: 154)], 2.5, shade)
        line([CGPoint(x: 628, y: 167), CGPoint(x: 640, y: 170), CGPoint(x: 652, y: 167)], 3.5, rgb(0.65, 0.33, 0.30))
        // Arms
        let hands = wrists(at: time)
        for (shoulder, wrist, out) in [(Self.rightShoulder, hands.right, -1.0), (Self.leftShoulder, hands.left, 1.0)] {
            let elbow = Self.elbow(shoulder, wrist, out)
            line([shoulder, elbow], 40, sleeve)
            line([elbow, wrist], 30, sleeve)
            let d = hypot(wrist.x - elbow.x, wrist.y - elbow.y)
            let u = CGPoint(x: (wrist.x - elbow.x) / d, y: (wrist.y - elbow.y) / d)
            line([CGPoint(x: wrist.x - 12 * u.x, y: wrist.y - 12 * u.y), CGPoint(x: wrist.x + 12 * u.x, y: wrist.y + 12 * u.y)], 20, skin)
            oval(wrist.x + 24 * u.x, wrist.y + 24 * u.y, 16, 16, skin)
            for spread in [-0.45, -0.15, 0.15, 0.45] {
                let v = CGPoint(x: u.x * cos(spread) - u.y * sin(spread), y: u.x * sin(spread) + u.y * cos(spread))
                line([CGPoint(x: wrist.x + 28 * u.x, y: wrist.y + 28 * u.y), CGPoint(x: wrist.x + 50 * v.x, y: wrist.y + 50 * v.y)], 7, skin)
            }
        }
        // Label every frame so this can never be mistaken for a real recording.
        c.saveGState()
        c.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        c.textPosition = CGPoint(x: 24, y: 40)
        let text = NSAttributedString(string: "SIMULATED TEST FIGURE", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateUIFontForLanguage(.system, 22, nil)!,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): rgb(0.5, 0.1, 0.1),
        ])
        CTLineDraw(CTLineCreateWithAttributedString(text), c)
        c.restoreGState()
    }

    private static func elbow(_ s: CGPoint, _ w: CGPoint, _ out: Double) -> CGPoint {
        let upper = 128.0, fore = 122.0
        let dx = w.x - s.x, dy = w.y - s.y
        let d = min(max(hypot(dx, dy), 20), upper + fore - 1)
        let along = (upper * upper - fore * fore + d * d) / (2 * d)
        let off = max(0, upper * upper - along * along).squareRoot()
        let ux = dx / d, uy = dy / d
        // Of the two solutions, take the one further from the body.
        let one = CGPoint(x: s.x + along * ux - off * uy, y: s.y + along * uy + off * ux)
        let two = CGPoint(x: s.x + along * ux + off * uy, y: s.y + along * uy - off * ux)
        return (one.x - two.x) * out > 0 ? one : two
    }
}
