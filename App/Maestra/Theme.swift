import SwiftUI

/// Colours from the project brief.
enum Theme {
    static let background = Color(red: 9 / 255, green: 19 / 255, blue: 38 / 255)
    static let card = Color(red: 22 / 255, green: 36 / 255, blue: 61 / 255)
    static let gold = Color(red: 252 / 255, green: 206 / 255, blue: 130 / 255)
    static let text = Color(red: 245 / 255, green: 247 / 255, blue: 250 / 255)
    static let secondary = Color(red: 181 / 255, green: 199 / 255, blue: 227 / 255)
    static let dominant = Color(red: 0.10, green: 0.62, blue: 1.0)
    static let sound = Color(red: 201 / 255, green: 133 / 255, blue: 0)
    static let beat = Color(red: 1.0, green: 0.90, blue: 0.15)
    // Checked together for colour-blind separation on the card background.
    static let mirroring = Color(red: 45 / 255, green: 176 / 255, blue: 186 / 255)
    static let independent = Color(red: 201 / 255, green: 65 / 255, blue: 127 / 255)
    static let resting = Color(red: 91 / 255, green: 110 / 255, blue: 145 / 255)
    // Score levels, always shown with their names.
    static let emerald = Color(red: 52 / 255, green: 199 / 255, blue: 123 / 255)
    static let orange = Color(red: 255 / 255, green: 159 / 255, blue: 67 / 255)
    static let red = Color(red: 255 / 255, green: 107 / 255, blue: 107 / 255)
    static let nonDominant = Color(red: 0.72, green: 0.36, blue: 1.0)
}

extension View {
    func card() -> some View {
        padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
