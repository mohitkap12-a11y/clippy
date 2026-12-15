import SwiftUI
import AppKit

/// Settings → Updates: automatic update choices, a manual check, and the
/// release notes of this and earlier versions.
struct UpdatesSettings: View {
    @ObservedObject private var updater = UpdaterManager.shared
    private let releases = Changelog.bundled()

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Clippy \(UpdaterManager.currentVersion)")
                            .font(.system(size: 15, weight: .semibold))
                        Text(statusLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check for Updates…") { updater.checkForUpdates() }
                        .disabled(!updater.isConfigured || !updater.canCheckForUpdates)
                }
                .padding(.vertical, 2)
            }

            Section {
                Toggle(isOn: Binding(
                    get: { updater.automaticallyChecks },
                    set: { updater.automaticallyChecks = $0 }
                )) {
                    Text("Check for updates automatically")
                    Text("Clippy looks for a new version once a day.")
                }
                Toggle(isOn: Binding(
                    get: { updater.automaticallyDownloads },
                    set: { updater.automaticallyDownloads = $0 }
                )) {
                    Text("Download and install updates automatically")
                    Text("Updates install quietly the next time Clippy quits. When off, Clippy asks first and shows what's new.")
                }
                .disabled(!updater.automaticallyChecks)
            } header: {
                Text("Automatic updates")
            } footer: {
                if !updater.isConfigured {
                    Label("This copy was built locally and can't receive updates. Your choices are saved and apply to release builds.",
                          systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("What's New") {
                if releases.isEmpty {
                    Text("Release notes appear here in app builds.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(releases.prefix(6).enumerated()), id: \.element.id) { index, release in
                        ReleaseNotesView(release: release,
                                         isCurrent: release.version == UpdaterManager.currentVersion,
                                         startsExpanded: index == 0)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: 560)
    }

    private var statusLine: String {
        let build = UpdaterManager.currentBuild
        var parts = [build.isEmpty ? "Local build" : "Build \(build)"]
        if let last = updater.lastCheck {
            parts.append("last checked \(last.formatted(.relative(presentation: .named)))")
        } else if updater.isConfigured {
            parts.append("not checked yet")
        }
        return parts.joined(separator: " · ")
    }
}

private struct ReleaseNotesView: View {
    let release: ChangelogRelease
    let isCurrent: Bool
    @State private var expanded: Bool

    init(release: ChangelogRelease, isCurrent: Bool, startsExpanded: Bool) {
        self.release = release
        self.isCurrent = isCurrent
        _expanded = State(initialValue: startsExpanded)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(release.notes, id: \.self) { note in
                    Text(Changelog.attributed(note))
                        .foregroundStyle(.secondary)
                }
                ForEach(release.groups) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        GroupPill(title: group.title)
                        ForEach(Array(group.items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Circle()
                                    .fill(Changelog.tint(for: group.title).opacity(0.8))
                                    .frame(width: 5, height: 5)
                                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                                Text(Changelog.attributed(item))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack(spacing: 8) {
                Text("Version \(release.version)")
                    .font(.system(size: 13, weight: .semibold))
                if isCurrent {
                    Text("Installed")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                        .foregroundStyle(Color.accentColor)
                }
                Spacer()
                if let date = release.date {
                    Text(date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { expanded.toggle() } }
        }
    }
}

private struct GroupPill: View {
    let title: String

    var body: some View {
        let tint = Changelog.tint(for: title)
        Label(title, systemImage: Changelog.symbol(for: title))
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(0.14)))
            .foregroundStyle(tint)
    }
}
