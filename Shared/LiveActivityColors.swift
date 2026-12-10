import SwiftUI

extension Color {
    /// Running-contraction accent for the Live Activity and Dynamic Island.
    /// Those surfaces are always dark, so this is a fixed color (brand coral,
    /// 8:1 on near-black) rather than an asset with light/dark appearances.
    static let liveActivityActive = Color(red: 1.0, green: 0x8A / 255.0, blue: 0x73 / 255.0)
}

extension Color {
    /// Start button fill on the always-dark Live Activity: the dark-appearance
    /// accent (#F4B860), paired with `Color(.onAccent)` text.
    static let liveActivityStart = Color(red: 0xF4 / 255.0, green: 0xB8 / 255.0, blue: 0x60 / 255.0)
}
