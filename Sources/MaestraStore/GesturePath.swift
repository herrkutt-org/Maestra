import MaestraMotion
import MaestraSound

extension MotionTrack {
    /// One hand's path in shoulder widths, for comparing with sound.
    public func gesturePath(_ side: Side) -> [GesturePoint] {
        let unit = shoulderWidth
        return trajectory(side).segments.joined().map { GesturePoint(time: $0.time, x: $0.x * width / unit, y: $0.y * height / unit) }
    }
}
