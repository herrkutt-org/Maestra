import CoreGraphics
import CoreVideo
import Foundation
import Vision

/// What one camera frame shows, for checking the setup before recording. Positions run from 0 to 1 from the top left.
public struct SetupSample: Sendable {
    public var time: Double
    public var size: CGSize
    public var head: CGPoint?
    public var neck: CGPoint?
    public var hips: CGPoint?
    public var shoulderWidth: Double?
    public var leftWrist = false
    public var rightWrist = false
    /// Average brightness, from 0 to 1.
    public var brightness: Double

    public init(time: Double, size: CGSize, brightness: Double) {
        self.time = time
        self.size = size
        self.brightness = brightness
    }

    /// Looks at one upright frame on the device.
    public init(_ image: CVPixelBuffer, time: Double) throws {
        self.init(time: time, size: CGSize(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image)),
                  brightness: Self.brightness(of: image))
        let request = VNDetectHumanBodyPoseRequest()
        try VNImageRequestHandler(cvPixelBuffer: image, orientation: .up).perform([request])
        typealias Joints = [VNHumanBodyPoseObservation.JointName: CGPoint]
        let bodies = (request.results ?? []).compactMap { body -> Joints? in
            (try? body.recognizedPoints(.all))?.filter { $0.value.confidence >= 0.3 }.mapValues { CGPoint(x: $0.location.x, y: 1 - $0.location.y) }
        }
        func width(_ joints: Joints) -> Double? {
            guard let l = joints[.leftShoulder], let r = joints[.rightShoulder] else { return nil }
            return hypot((l.x - r.x) * size.width, (l.y - r.y) * size.height)
        }
        guard let joints = bodies.max(by: { width($0) ?? 0 < width($1) ?? 0 }) else { return }
        head = joints[.nose] ?? joints[.leftEye] ?? joints[.rightEye]
        neck = joints[.neck]
        hips = joints[.root] ?? joints[.leftHip] ?? joints[.rightHip]
        shoulderWidth = width(joints)
        leftWrist = joints[.leftWrist] != nil
        rightWrist = joints[.rightWrist] != nil
    }

    private static func brightness(of image: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        // The first plane of the camera's format is brightness. Other formats are read as four bytes a pixel.
        let isPlanar = CVPixelBufferIsPlanar(image)
        guard let base = isPlanar ? CVPixelBufferGetBaseAddressOfPlane(image, 0) : CVPixelBufferGetBaseAddress(image) else { return 0 }
        let row = isPlanar ? CVPixelBufferGetBytesPerRowOfPlane(image, 0) : CVPixelBufferGetBytesPerRow(image)
        let bytes = base.assumingMemoryBound(to: UInt8.self), pixel = isPlanar ? 1 : 4
        var sum = 0, count = 0
        for y in stride(from: 0, to: CVPixelBufferGetHeight(image), by: 24) {
            for x in stride(from: 0, to: CVPixelBufferGetWidth(image), by: 24) {
                sum += Int(bytes[y * row + x * pixel + (isPlanar ? 0 : 1)])
                count += 1
            }
        }
        return count > 0 ? Double(sum) / Double(count) / 255 : 0
    }
}

/// Turns recent camera frames into advice. Nothing here stops the conductor from recording.
public struct SetupMonitor: Sendable {
    public enum Item: String, CaseIterable, Sendable {
        case sideways, person, distance, hands, hips, light
    }

    public struct Check: Equatable, Sendable, Identifiable {
        public var item: Item
        public var isGood: Bool
        public var text: String
        public var id: Item { item }
    }

    /// Long enough to ride out a moment when a hand is hidden.
    static let memory = 2.0
    private var samples: [SetupSample] = []

    public init() {}

    public mutating func add(_ sample: SetupSample) {
        samples.append(sample)
        samples.removeAll { sample.time - $0.time > Self.memory }
    }

    public var checks: [Check] {
        guard let last = samples.last else { return [] }
        var result: [Check] = []
        func add(_ item: Item, _ isGood: Bool, _ good: String, _ fix: String) {
            result.append(Check(item: item, isGood: isGood, text: isGood ? good : fix))
        }
        add(.sideways, last.size.width > last.size.height, "Phone is sideways", "Turn the phone sideways")
        add(.light, median(samples.map(\.brightness)) >= 0.18, "Enough light", "Too dark. Add light in front of you")
        guard seen({ $0.head != nil && $0.neck != nil }) else {
            add(.person, false, "", "Stand where your head and shoulders can be seen")
            return result
        }
        add(.person, true, "Head and shoulders in view", "")
        if let advice = distance { add(.distance, advice.isEmpty, "Good distance, with room to conduct", advice) }
        add(.hands, seen { $0.leftWrist && $0.rightWrist }, "Both hands in view", "Raise both hands so they can be seen")
        add(.hips, seen { $0.hips != nil }, "Body in view down to the hips", "Hips are hidden. Lower the music stand, or tilt the phone down")
        return result
    }

    public var isReady: Bool {
        let all = checks
        return all.count == Item.allCases.count && all.allSatisfy(\.isGood)
    }

    private func seen(_ condition: (SetupSample) -> Bool) -> Bool {
        !samples.isEmpty && Double(samples.filter(condition).count) >= 0.6 * Double(samples.count)
    }

    /// Empty when there is room for large gestures and the conductor is not too small.
    private var distance: String? {
        // Neck to hips, or its usual proportion to the shoulders when the hips are hidden.
        let found = samples.compactMap { sample -> (x: Double, y: Double, torso: Double, size: CGSize)? in
            guard let neck = sample.neck else { return nil }
            let fromShoulders: Double? = sample.shoulderWidth.map { $0 * 1.3 }
            let toHips: Double? = sample.hips.map { hypot(($0.x - neck.x) * sample.size.width, ($0.y - neck.y) * sample.size.height) }
            guard let torso = [fromShoulders, toHips].compactMap({ $0 }).max() else { return nil }
            return (neck.x * sample.size.width, neck.y * sample.size.height, torso, sample.size)
        }
        guard let size = found.last?.size else { return nil }
        let x = median(found.map(\.x)), y = median(found.map(\.y)), torso = median(found.map(\.torso))
        if torso < 0.1 * size.height { return "Move closer to the phone" }
        // About an arm's length above the shoulders and to each side.
        let side = 1.5 * torso, above = 1.3 * torso
        if 2 * side > size.width || above + torso > size.height { return "Step back, to leave room for large gestures" }
        if x < side || x > size.width - side { return "Move towards the middle of the picture" }
        if y < above { return "Tilt the phone up, to leave room above your head" }
        return ""
    }

    private func median(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.sorted()[values.count / 2] }
}
