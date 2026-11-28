// SPDX-License-Identifier: GPL-3.0-or-later
// Auntie Sounds: an unofficial player for BBC radio on Apple TV. Not produced or endorsed by the BBC.
import SwiftUI

extension Color {
    /// BBC Sounds orange (#eb6108).
    static let auntie = Color(red: 0xEB / 255, green: 0x61 / 255, blue: 0x08 / 255)
    /// A warm near-black behind everything.
    static let auntieBackground = Color(red: 0.045, green: 0.025, blue: 0.02)
}

/// The app's background: warm near-black with a faint orange glow at the top left.
struct AppBackground: View {
    var body: some View {
        LinearGradient(colors: [Color.auntie.opacity(0.16), Color.auntieBackground], startPoint: .topLeading, endPoint: .center)
            .background(Color.auntieBackground).ignoresSafeArea()
    }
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

/// The logo at the top left and a pill of tabs centred on the screen, as in Beeb; the chosen tab's content below.
struct AppShell: View {
    @State private var tab = AppTab.radio
    /// Each tab's pages (category, show…), so Back can step through them and switching tabs keeps your place.
    @State private var paths: [AppTab: NavigationPath] = [:]
    @FocusState private var focusedTab: AppTab?

    private func path(_ tab: AppTab) -> Binding<NavigationPath> {
        Binding(get: { paths[tab] ?? NavigationPath() }, set: { paths[tab] = $0 })
    }
    private var hasPageToClose: Bool { !(paths[tab]?.isEmpty ?? true) }

    var body: some View {
        ZStack(alignment: .top) {
            AppBackground()
            VStack(spacing: 0) {
                header
                Group {
                    switch tab {
                    case .radio: RadioView()
                    case .shows: ShowsView(path: path(.shows))
                    case .podcasts: PodcastsView(path: path(.podcasts))
                    case .browse: BrowseView(path: path(.browse))
                    case .search: SearchView(path: path(.search))
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // Arriving in the tabs from the content always lands on the current tab, as in Beeb.
        .onChange(of: focusedTab) { old, new in
            if old == nil, let new, new != tab { focusedTab = tab }
        }
        // Menu closes the page that's open; with none, it goes up to the tabs; from the tabs it leaves the app.
        .onExitCommand(perform: hasPageToClose || focusedTab == nil ? goBack : nil)
    }
    private func goBack() {
        if hasPageToClose { paths[tab]?.removeLast() } else { focusedTab = tab }
    }

    private var header: some View {
        ZStack {
            HStack {
                AuntieLogo()
                Spacer()
            }
            tabPill   // centred on the screen, whatever the logo's width
        }
        .padding(.horizontal, 64).padding(.top, 36).padding(.bottom, 12)
        .focusSection()
    }
    private var tabPill: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { value in
                Button {
                    if tab == value { paths[value] = NavigationPath() }   // pressing the current tab goes back to its top
                    tab = value
                } label: {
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
    }
}

private struct TabPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.7 : 1) }
}

/// The Auntie Sounds mark: radio waves in an orange disc, with "Auntie" over a spaced-out orange "SOUNDS".
struct AuntieLogo: View {
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(LinearGradient(colors: [Color.auntie, Color(red: 0.75, green: 0.3, blue: 0.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 46, height: 46)
                .overlay { Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 20, weight: .bold)).foregroundStyle(.white) }
                .shadow(color: Color.auntie.opacity(0.45), radius: 12)
            VStack(alignment: .leading, spacing: -4) {
                Text("Auntie").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                Text("SOUNDS").font(.system(size: 15, weight: .heavy)).tracking(5).foregroundStyle(Color.auntie)
            }
        }
        .accessibilityElement(children: .combine).accessibilityLabel("Auntie Sounds")
    }
}
