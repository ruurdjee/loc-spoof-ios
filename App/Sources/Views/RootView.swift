import SwiftUI
import LocSpoofCore

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            StatusBarView()
            TabView(selection: $model.selectedTab) {
                SetupView()
                    .tabItem { Label("Setup", systemImage: "gearshape") }
                    .tag(AppTab.setup)
                MapScreen()
                    .tabItem { Label("Kaart", systemImage: "map") }
                    .tag(AppTab.map)
                FavoritesView()
                    .tabItem { Label("Favorieten", systemImage: "star") }
                    .tag(AppTab.favorites)
            }
        }
        .sheet(item: $model.presentedAdvice) { item in
            AdviceSheet(advice: item.advice)
        }
        .onChange(of: scenePhase) { _, phase in
            model.scenePhaseChanged(phase)
        }
    }
}

/// Always-visible status: connected, DDI mounted, active fake location.
struct StatusBarView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let snapshot = model.snapshot
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                StatusChip(label: "Verbonden", value: snapshot.connected ? "ja" : "nee",
                           color: snapshot.connected ? .green : .red)
                StatusChip(label: "DDI", value: ddiText(snapshot.ddiMounted),
                           color: ddiColor(snapshot.ddiMounted))
                Spacer(minLength: 0)
                if model.isBusy {
                    ProgressView().controlSize(.small)
                }
            }
            HStack(spacing: 6) {
                Image(systemName: snapshot.activeLocation == nil ? "location.slash" : "location.fill")
                    .foregroundStyle(snapshot.activeLocation == nil ? Color.secondary : Color.red)
                Text(snapshot.activeLocation.map { "Nep-locatie: \($0.formatted)" } ?? "Geen nep-locatie actief")
                    .font(.footnote.monospacedDigit())
                    .lineLimit(1)
            }
            if let activity = snapshot.activity {
                Text(activity).font(.caption).foregroundStyle(.secondary)
            }
            if let warning = snapshot.warning {
                Text(warning).font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .accessibilityElement(children: .combine)
    }

    private func ddiText(_ mounted: Bool?) -> String {
        switch mounted {
        case .some(true): return "gemount"
        case .some(false): return "niet gemount"
        case .none: return "onbekend"
        }
    }

    private func ddiColor(_ mounted: Bool?) -> Color {
        switch mounted {
        case .some(true): return .green
        case .some(false): return .red
        case .none: return .gray
        }
    }
}

private struct StatusChip: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text("\(label): ").font(.footnote) + Text(value).font(.footnote.bold())
        }
    }
}

/// Step-by-step explanation of a problem.
struct AdviceSheet: View {
    let advice: Advice
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Wat je kunt doen") {
                    ForEach(Array(advice.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(index + 1).").bold()
                            Text(step)
                        }
                    }
                }
                if !advice.technical.isEmpty {
                    Section("Technische details") {
                        Text(advice.technical)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle(advice.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sluiten") { dismiss() }
                }
            }
        }
    }
}
