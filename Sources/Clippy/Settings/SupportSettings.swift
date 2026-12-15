import SwiftUI
import AppKit

/// Where to send people who want to support Clippy. Same accounts as MacPeek.
enum SupportLinks {
    static let sponsorGithub = URL(string: "https://github.com/sponsors/mohitkap12-a11y")!
    static let sponsorPaypal = URL(string: "https://paypal.me/mkapoor91")!
    static let website = URL(string: "https://mohitkap12-a11y.github.io/clippy/")!
}

/// Other apps by the same developer, shown under "Apps you can try".
struct SiblingApp: Identifiable {
    enum Icon { case image(String), symbol(String, Color, Color) }

    let id: String
    let name: String
    let tagline: String
    let url: URL
    let icon: Icon
    /// Screenshot base name in Resources/Support; a "-dark" variant is used in dark mode when present.
    let shot: String
    let shotExtension: String

    static let all: [SiblingApp] = [
        SiblingApp(id: "macpeek", name: "MacPeek",
                   tagline: "A menu bar window into your Mac: CPU, GPU, memory, ports, displays and more.",
                   url: URL(string: "https://www.macpeekapp.com")!,
                   icon: .image("macpeek-icon"), shot: "macpeek-shot", shotExtension: "jpg"),
        SiblingApp(id: "remote", name: "MacPeek Remote",
                   tagline: "All your Macs, live in one window. Alerts, history and search across every Mac.",
                   url: URL(string: "https://remote.macpeekapp.com/")!,
                   icon: .symbol("waveform.path.ecg", Color(white: 0.22), Color(white: 0.06)),
                   shot: "remote-shot", shotExtension: "jpg"),
        SiblingApp(id: "betterterminal", name: "Better Terminal",
                   tagline: "A fast terminal with workspaces, pane layouts and per-tab history that remembers where you left off.",
                   url: URL(string: "https://mohitkap12-a11y.github.io/Better-Terminal/")!,
                   icon: .image("betterterminal-icon"), shot: "betterterminal-shot", shotExtension: "jpg"),
    ]

    static func image(_ name: String, ext: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Support") else { return nil }
        return NSImage(contentsOf: url)
    }

    func screenshot(dark: Bool) -> NSImage? {
        (dark ? Self.image(shot + "-dark", ext: shotExtension) : nil) ?? Self.image(shot, ext: shotExtension)
    }
}

/// Settings → Support: a gentle, optional ask, plus other apps worth trying.
struct SupportSettings: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.pink)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.pink.opacity(0.12)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Clippy is free.").font(.headline)
                        Text("If it saves you time, you can help keep it maintained and growing. Entirely optional, and nothing in the app depends on it.")
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.bottom, 2)

                SupportCard(symbol: "heart.fill", title: "Sponsor on GitHub",
                            detail: "Recurring or one-time support through GitHub Sponsors.",
                            url: SupportLinks.sponsorGithub)
                SupportCard(symbol: "creditcard", title: "Donate with PayPal",
                            detail: "A one-time contribution of any amount.",
                            url: SupportLinks.sponsorPaypal)
                ShareLink(item: SupportLinks.website,
                          subject: Text("Clippy"),
                          message: Text("Clipboard history for your Mac")) {
                    CardRow(symbol: "square.and.arrow.up", title: "Tell a friend",
                            detail: "Share the Clippy website. Word of mouth helps just as much.",
                            trailing: "chevron.right")
                }
                .buttonStyle(.plain)
                .themedCard()

                Text("APPS YOU CAN TRY")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 10)

                ForEach(SiblingApp.all) { app in
                    AppCard(app: app, dark: scheme == .dark)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 620)
    }
}

private struct CardRow: View {
    let symbol: String
    let title: String
    let detail: String
    var trailing = "arrow.up.right"

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 16)).frame(width: 24)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: trailing).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct SupportCard: View {
    let symbol: String
    let title: String
    let detail: String
    let url: URL

    var body: some View {
        Link(destination: url) { CardRow(symbol: symbol, title: title, detail: detail) }
            .buttonStyle(.plain)
            .themedCard()
            .accessibilityLabel("\(title). \(detail)")
    }
}

private struct AppCard: View {
    let app: SiblingApp
    let dark: Bool
    @State private var hovering = false

    var body: some View {
        Link(destination: app.url) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    AppIconView(icon: app.icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).font(.system(size: 14, weight: .semibold))
                        Text(app.tagline).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Text("Learn more")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor.opacity(hovering ? 0.2 : 0.12)))
                        .foregroundStyle(Color.accentColor)
                }
                if let shot = app.screenshot(dark: dark) {
                    Image(nsImage: shot)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 170, alignment: .top)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .themedCard()
        .onHover { hovering = $0 }
        .accessibilityLabel("\(app.name). \(app.tagline)")
    }
}

private struct AppIconView: View {
    let icon: SiblingApp.Icon

    var body: some View {
        switch icon {
        case .image(let name):
            if let img = SiblingApp.image(name, ext: "png") {
                Image(nsImage: img).resizable().frame(width: 44, height: 44)
            } else {
                placeholder("app.fill", .gray, .gray)
            }
        case .symbol(let symbol, let top, let bottom):
            placeholder(symbol, top, bottom)
        }
    }

    private func placeholder(_ symbol: String, _ top: Color, _ bottom: Color) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            .frame(width: 40, height: 40)
            .overlay(Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(.white))
            .padding(2)
    }
}

private extension View {
    /// The card look used across MacPeek's support page, for light and dark.
    func themedCard() -> some View {
        padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.09)))
    }
}
