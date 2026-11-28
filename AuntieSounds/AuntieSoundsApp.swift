// SPDX-License-Identifier: GPL-3.0-or-later
// Auntie Sounds: an unofficial player for BBC radio on Apple TV. Not produced or endorsed by the BBC.
import SwiftUI

@main
struct AuntieSoundsApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0.035, green: 0.015, blue: 0.055).ignoresSafeArea()
                RadioView()
            }.tint(.pink).preferredColorScheme(.dark)
        }
    }
}
