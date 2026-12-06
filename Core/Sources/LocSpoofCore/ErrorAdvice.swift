import Foundation

/// The step in which something went wrong.
public enum FailureStage: String, Sendable {
    case pairingFile
    case vpn
    case tunnel
    case ddiDownload
    case ddiMount
    case instruments
    case location
}

/// A Dutch, step-by-step explanation for the user.
public struct Advice: Equatable, Sendable {
    public let title: String
    public let steps: [String]
    /// Raw technical message, shown small underneath for troubleshooting.
    public let technical: String

    public init(title: String, steps: [String], technical: String) {
        self.title = title
        self.steps = steps
        self.technical = technical
    }
}

public enum ErrorAdvisor {
    static let vpnSteps = [
        "Open de app LocalDevVPN.",
        "Zet de VPN aan en wacht tot er \"Verbonden\" staat (bovenin verschijnt \"VPN\").",
        "Zorg dat je met wifi verbonden bent.",
        "Ontgrendel je iPhone en kom terug naar deze app.",
        "Tik op \"Verbinden\" om het opnieuw te proberen.",
    ]

    static let newPairingSteps = [
        "Sluit je iPhone met een kabel aan op je Windows-pc en ontgrendel hem.",
        "Maak in iloader (Manage Pairing File → Export) een nieuw pairing-bestand.",
        "Zet het bestand via iCloud Drive of OneDrive in de Bestanden-app.",
        "Ga in deze app naar Setup en tik op \"Pairing-bestand importeren\".",
    ]

    public static func advice(stage: FailureStage, message: String) -> Advice {
        let lower = message.lowercased()

        func has(_ needles: String...) -> Bool { needles.contains { lower.contains($0) } }

        switch stage {
        case .pairingFile:
            return Advice(
                title: "Pairing-bestand ontbreekt of is ongeldig",
                steps: newPairingSteps,
                technical: message)

        case .vpn:
            return Advice(title: "LocalDevVPN lijkt niet actief", steps: vpnSteps, technical: message)

        case .tunnel:
            if has("refused", "timed out", "timeout", "unreachable", "no route", "os error 61",
                   "os error 60", "os error 65", "os error 51", "connect:", "network is down") {
                return Advice(title: "Geen verbinding met je iPhone via de VPN", steps: vpnSteps, technical: message)
            }
            if has("pair", "verify", "unauthorized", "rejected", "signature", "auth") {
                return Advice(
                    title: "Je iPhone accepteert het pairing-bestand niet",
                    steps: ["Dit gebeurt vaak na het wijzigen van je toegangscode of na het resetten van netwerkinstellingen."]
                        + newPairingSteps,
                    technical: message)
            }
            var steps: [String] = ["Ontgrendel je iPhone."]
            steps.append(contentsOf: vpnSteps.dropFirst())
            steps.append("Lukt het nog steeds niet? Maak een nieuw pairing-bestand (zie README).")
            return Advice(title: "Verbinding opzetten mislukt", steps: steps, technical: message)

        case .ddiDownload:
            return Advice(
                title: "Developer Disk Image downloaden mislukt",
                steps: [
                    "Controleer of je internet hebt (wifi of mobiel).",
                    "De bestanden komen van github.com; probeer het later opnieuw als GitHub traag is.",
                    "Tik op \"Verbinden\" om opnieuw te downloaden.",
                ],
                technical: message)

        case .ddiMount:
            return Advice(
                title: "Developer Disk Image mounten mislukt",
                steps: [
                    "Controleer dat Ontwikkelaarsmodus aan staat: Instellingen → Privacy en beveiliging → Ontwikkelaarsmodus.",
                    "Houd je iPhone ontgrendeld tijdens het mounten.",
                    "Het mounten vraagt Apple om een handtekening: zorg voor internet.",
                    "Helpt dat niet: zet Ontwikkelaarsmodus uit, herstart de iPhone, zet hem weer aan en probeer opnieuw.",
                ],
                technical: message)

        case .instruments:
            return Advice(
                title: "Locatiedienst van de iPhone niet bereikbaar",
                steps: [
                    "Dit betekent meestal dat de Developer Disk Image niet (meer) gemount is, bijvoorbeeld na een herstart.",
                    "Tik op \"Verbinden\"; de app mount de image dan opnieuw.",
                    "Controleer dat Ontwikkelaarsmodus aan staat.",
                ],
                technical: message)

        case .location:
            return Advice(
                title: "Locatie zetten mislukt",
                steps: [
                    "Controleer dat LocalDevVPN nog verbonden is.",
                    "Tik op \"Verbinden\" en probeer het opnieuw.",
                ],
                technical: message)
        }
    }
}
