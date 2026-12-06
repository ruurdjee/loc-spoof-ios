import SwiftUI
import UniformTypeIdentifiers
import LocSpoofCore

struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showImporter = false

    var body: some View {
        NavigationStack {
            Form {
                pairingSection
                vpnSection
                connectionSection
                if let advice = model.lastAdvice {
                    problemSection(advice)
                }
                advancedSection
                aboutSection
            }
            .navigationTitle("Setup")
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item]) { result in
                switch result {
                case .success(let url): model.importPairingFile(from: url)
                case .failure(let error): model.reportImporterFailure(error)
                }
            }
        }
    }

    private var pairingSection: some View {
        Section {
            Label(model.hasPairingFile ? "Pairing-bestand aanwezig" : "Nog geen pairing-bestand",
                  systemImage: model.hasPairingFile ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(model.hasPairingFile ? .green : .red)
            Button(model.hasPairingFile ? "Ander pairing-bestand importeren" : "Pairing-bestand importeren") {
                showImporter = true
            }
        } header: {
            Text("1. Pairing-bestand")
        } footer: {
            Text("Maak het bestand één keer op je Windows-pc met iloader (Manage Pairing File → Export), zet het in iCloud Drive of OneDrive en kies het hier. Het wordt in de app bewaard.")
        }
    }

    private var vpnSection: some View {
        Section {
            HStack {
                vpnLabel
                Spacer()
                if model.vpnStatus == .checking { ProgressView() }
            }
            Button("Controleer LocalDevVPN") { model.checkVPN() }
                .disabled(model.vpnStatus == .checking)
        } header: {
            Text("2. LocalDevVPN")
        } footer: {
            Text("Open LocalDevVPN en zet de VPN aan. Deze app praat via die tunnel met je eigen iPhone. Laat de VPN aan zolang je een nep-locatie gebruikt.")
        }
    }

    @ViewBuilder
    private var vpnLabel: some View {
        switch model.vpnStatus {
        case .unknown:
            Label("Nog niet gecontroleerd", systemImage: "questionmark.circle")
        case .checking:
            Label("Controleren…", systemImage: "antenna.radiowaves.left.and.right")
        case .active(let endpoint):
            Label("Actief – \(endpoint)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .activeNoService(let endpoint):
            Label("VPN actief, maar geen antwoord op \(endpoint). Controleer de poort onder Geavanceerd of herstart LocalDevVPN.",
                  systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .inactive(let endpoint):
            Label("Niet bereikbaar (\(endpoint)). Zet LocalDevVPN aan en zorg voor wifi.",
                  systemImage: "xmark.circle").foregroundStyle(.red)
        }
    }

    private var connectionSection: some View {
        Section {
            Button {
                model.connect()
            } label: {
                Label(model.snapshot.connected ? "Opnieuw verbinden" : "Verbinden", systemImage: "link")
            }
            .disabled(model.isBusy || !model.hasPairingFile)
            if let endpoint = model.snapshot.endpoint {
                LabeledContent("Adres", value: endpoint)
            }
        } header: {
            Text("3. Verbinden met je iPhone")
        } footer: {
            Text("Bij de eerste keer downloadt de app de Developer Disk Image (van github.com) en mount die. Daarvoor moet Ontwikkelaarsmodus aan staan: Instellingen → Privacy en beveiliging → Ontwikkelaarsmodus.")
        }
    }

    private func problemSection(_ advice: Advice) -> some View {
        Section("Laatste probleem: \(advice.title)") {
            ForEach(Array(advice.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1).").bold()
                    Text(step)
                }
            }
            if !advice.technical.isEmpty {
                Text(advice.technical)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }

    private var advancedSection: some View {
        Section {
            LabeledContent("Tunnel-IP") {
                TextField(ConnectionSettings.defaultTargetIP, text: $model.targetIP)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
            }
            LabeledContent("Poort") {
                TextField("automatisch", text: $model.portText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
            if let problem = model.settingsProblem {
                Text(problem).font(.footnote).foregroundStyle(.red)
            }
            Button("Standaardwaarden") { model.resetConnectionSettings() }
        } header: {
            Text("Geavanceerd")
        } footer: {
            Text("Laat dit normaal staan. De poort wordt automatisch gevonden (Bonjour); lukt dat niet, dan wordt \(String(ConnectionSettings.fallbackPort)) gebruikt.")
        }
    }

    private var aboutSection: some View {
        Section("Over") {
            Text("Gebruikt de open-source library idevice (MIT-licentie, © Jackson Coxson). De nep-locatie blijft alleen actief zolang deze app draait en LocalDevVPN aan staat.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
