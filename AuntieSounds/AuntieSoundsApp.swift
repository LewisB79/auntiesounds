// SPDX-License-Identifier: GPL-3.0-or-later
// Auntie Sounds: an unofficial player for BBC radio on Apple TV. Not produced or endorsed by the BBC.
import SwiftUI

extension Color {
    /// BBC Sounds orange (#eb6108).
    static let auntie = Color(red: 0xEB / 255, green: 0x61 / 255, blue: 0x08 / 255)
    /// A warm near-black behind everything.
    static let auntieBackground = Color(red: 0.045, green: 0.025, blue: 0.02)
}

@main
struct AuntieSoundsApp: App {
    var body: some Scene {
        WindowGroup {
            AppShell().tint(Color.auntie).preferredColorScheme(.dark)
        }
    }
}

enum AppTab: String, CaseIterable {
    case radio = "Radio", shows = "Shows", podcasts = "Podcasts", browse = "Browse", search = "Search"
    var icon: String {
        switch self {
        case .radio: "dot.radiowaves.left.and.right"
        case .shows: "square.stack"
        case .podcasts: "mic"
        case .browse: "square.grid.2x2"
        case .search: "magnifyingglass"
        }
    }
}

/// The logo at the top left and a pill of tabs, as in Beeb; the chosen tab's content below.
struct AppShell: View {
    @State private var tab = AppTab.radio
    @FocusState private var focusedTab: AppTab?

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color.auntie.opacity(0.16), Color.auntieBackground], startPoint: .topLeading, endPoint: .center)
                .background(Color.auntieBackground).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Group {
                    switch tab {
                    case .radio: RadioView()
                    case .shows: ShowsView()
                    case .podcasts: PodcastsView()
                    case .browse: BrowseView()
                    case .search: SearchView()
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // Arriving in the tabs from the content always lands on the current tab, as in Beeb.
        .onChange(of: focusedTab) { old, new in
            if old == nil, let new, new != tab { focusedTab = tab }
        }
        // Menu from the content goes back up to the tabs; from the tabs it leaves the app as usual.
        .onExitCommand(perform: focusedTab == nil ? { focusedTab = tab } : nil)
    }

    private var header: some View {
        HStack(spacing: 32) {
            AuntieLogo()
            Spacer(minLength: 12)
            HStack(spacing: 4) {
                ForEach(AppTab.allCases, id: \.self) { value in
                    Button { tab = value } label: {
                        HStack(spacing: 8) { Image(systemName: value.icon); Text(value.rawValue) }
                            .font(.system(size: 22, weight: .semibold))
                            .padding(.horizontal, 20).padding(.vertical, 14)
                            .foregroundStyle(focusedTab == value ? Color.black : .white.opacity(tab == value ? 1 : 0.7))
                            .background {
                                Capsule().fill(focusedTab == value ? Color.white : tab == value ? .white.opacity(0.13) : .clear)
                                    .shadow(color: Color.auntie.opacity(focusedTab == value ? 0.6 : 0), radius: 20)
                            }
                    }
                    .buttonStyle(TabPillStyle()).focused($focusedTab, equals: value).focusEffectDisabled()
                    .accessibilityAddTraits(tab == value ? .isSelected : [])
                }
            }
            .padding(8)
            .background {
                Capsule().fill(.ultraThinMaterial)
                    .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1) }
                    .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 64).padding(.top, 36).padding(.bottom, 12)
        .focusSection()
    }
}

private struct TabPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.7 : 1) }
}

/// The Auntie Sounds mark: orange radio waves in a rounded square, and the name.
struct AuntieLogo: View {
    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12).fill(Color.auntie)
                .frame(width: 52, height: 52)
                .overlay { Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 26, weight: .bold)).foregroundStyle(.white) }
                .shadow(color: Color.auntie.opacity(0.5), radius: 14)
            Text("Auntie Sounds").font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
        }
        .accessibilityElement(children: .combine).accessibilityLabel("Auntie Sounds")
    }
}
