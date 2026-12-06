# LocSpoof

Een eigen iOS-app (SwiftUI) die de GPS-locatie van je **eigen** iPhone simuleert, zonder pc na de eerste setup.
Het is dezelfde ontwikkelaarsfunctie die Xcode gebruikt. De app praat via de VPN-app **LocalDevVPN** met de
ontwikkelaarsdiensten van je iPhone, met de open-source library [idevice](https://github.com/jkcoxson/idevice).

> De nep-locatie blijft alleen actief zolang deze app draait en LocalDevVPN aan staat.
> Sluit je de app (wegvegen), zet je de VPN uit of herstart je de iPhone, dan geldt weer je echte locatie.

---

## Wat heb je nodig

- iPhone met iOS 17 of nieuwer (getest bedoeld voor iOS 26)
- Windows-pc met USB-kabel (alleen voor de eerste setup)
- Gratis Apple ID
- [SideStore](https://sidestore.io) op je iPhone (om de app te installeren en te vernieuwen)
- De gratis App Store-app [LocalDevVPN](https://apps.apple.com/app/id6755608044)

---

## 1. Pairing-bestand maken op Windows

Het pairing-bestand is de "sleutel" waarmee de app met je iPhone mag praten. Je maakt het één keer.

**Methode A: iloader (aanbevolen, met venster)**

1. Installeer **iTunes** voor Windows ([apple.co/ms](https://apple.co/ms)); dat levert het USB-stuurprogramma.
2. Download iloader voor Windows: [iloader-windows-x64.msi](https://github.com/nab138/iloader/releases/latest/download/iloader-windows-x64.msi) en installeer het.
3. Sluit je iPhone met de kabel aan, ontgrendel hem en tik op **Vertrouw** als daarom gevraagd wordt.
4. Open iloader, kies je iPhone en klik op **Manage Pairing File**.
5. Klik op **Export** en sla het bestand op (bijv. `pairingFile.plist`).

**Methode B: idevice-tools (opdrachtregel)**

1. Installeer iTunes (zie hierboven).
2. Download en pak uit: [idevice-tools-windows-v0.1.68.zip](https://github.com/jkcoxson/idevice/releases/download/v0.1.68/idevice-tools-windows-v0.1.68.zip).
3. Sluit de iPhone aan en ontgrendel hem. Voer in PowerShell, in de uitgepakte map, uit:
   ```powershell
   .\idevice-tools.exe rppairing pair MijnPC pairingFile.plist
   ```

**Daarna:** zet `pairingFile.plist` in **iCloud Drive** of **OneDrive**, zodat je het op de iPhone in de Bestanden-app ziet.

> Houd dit bestand privé: het geeft toegang tot je iPhone. Wijzig je je toegangscode, dan moet je een nieuw bestand maken.

---

## 2. Ontwikkelaarsmodus aanzetten

Ontwikkelaarsmodus verschijnt pas nadat er een zelf-geïnstalleerde app op staat (bijvoorbeeld SideStore).

1. Open **Instellingen → Privacy en beveiliging → Ontwikkelaarsmodus**.
2. Zet de schakelaar aan en tik op **Herstart**.
3. Na de herstart: ontgrendel en tik op **Zet aan**.

---

## 3. LocalDevVPN installeren

1. Installeer [LocalDevVPN](https://apps.apple.com/app/id6755608044) uit de App Store (gratis).
2. Open de app en zet de VPN aan. Sta de VPN-configuratie toe.
3. Laat de VPN aan zolang je een nep-locatie gebruikt. Wifi wordt aangeraden.

---

## 4. De .ipa downloaden uit GitHub Actions

1. Open je repository op github.com → tab **Actions**.
2. Klik op de laatste groene run van **Build unsigned IPA**.
3. Download onderaan bij **Artifacts** het bestand **LocSpoof-ipa** (een .zip).
4. Pak het uit: daarin zit `LocSpoof.ipa`. Zet dat in iCloud Drive/OneDrive of stuur het naar je iPhone.

Een nieuwe build start automatisch bij elke push. Starten met de hand kan via **Actions → Build unsigned IPA → Run workflow**.

---

## 5. Sideloaden met SideStore

1. Open op je iPhone **SideStore** → tab **My Apps**.
2. Tik op **+** en kies `LocSpoof.ipa` in de Bestanden-app.
3. Wacht tot de installatie klaar is. LocSpoof staat nu op je beginscherm.

Met een gratis Apple ID kun je maximaal 3 zelf-geïnstalleerde apps tegelijk actief hebben (SideStore telt mee).

## 6. Elke 7 dagen opnieuw ondertekenen

Apps met een gratis Apple ID verlopen na **7 dagen**.

1. Open SideStore (met LocalDevVPN aan) → **My Apps**.
2. Tik op **Refresh All** voordat de teller op 0 staat.
3. Is de app toch verlopen: installeer de .ipa opnieuw zoals in stap 5. Je favorieten en pairing-bestand blijven bewaard zolang je de app niet verwijdert.

---

## 7. De app gebruiken

**Eerste keer (tab Setup)**

1. Tik op **Pairing-bestand importeren** en kies je `pairingFile.plist`.
2. Zet LocalDevVPN aan en tik op **Controleer LocalDevVPN**. Je moet "Actief" zien.
3. Tik op **Verbinden**. Sta "Apparaten op lokaal netwerk zoeken" toe als iOS daarom vraagt.
   De eerste keer downloadt de app de Developer Disk Image (van github.com) en mount die. Dat duurt even.
4. In de statusbalk bovenin staat nu **Verbonden: ja** en **DDI: gemount**.

**Locatie zetten (tab Kaart)**

1. Tik op de kaart of zoek een adres (je kunt ook coördinaten typen, zoals `52.37, 4.89`).
2. Tik op **Zet locatie**. Sta locatietoegang toe ("Bij gebruik van app"): daardoor blijft de app op de achtergrond actief.
3. Open Apple Kaarten: je blauwe stip staat nu op de gekozen plek.
4. Tik op **Echte locatie herstellen** om terug te gaan naar je echte locatie.

**Favorieten**

- Tik op de kaart op **Bewaar als favoriet** en geef een naam.
- Tab **Favorieten**: tik op een favoriet om hem op de kaart te kiezen; veeg naar links om te verwijderen.

Bij elke fout toont de app een stap-voor-stapuitleg.

---

## Bekende beperkingen

- De nep-locatie werkt **alleen zolang de app draait**. Wegvegen uit de appkiezer, LocalDevVPN uit of een herstart zet de echte locatie terug. iOS kan de app bij geheugentekort alsnog sluiten.
- Op de achtergrond houdt de app zichzelf actief met locatie-updates (blauw locatie-icoon). Dat kost wat extra batterij.
- Na een herstart van de iPhone moet de Developer Disk Image opnieuw gemount worden; de app doet dat automatisch bij **Verbinden**.
- Werkt mogelijk alleen met wifi aan (de VPN-route is niet getest op alleen mobiele data).
- Een nieuw pairing-bestand is nodig na het wijzigen van je toegangscode.
- Vanaf iOS 26.4 gebruikt de app de "Cryptex"-methode om de DDI te mounten, daaronder de "Personalized"-methode; mislukt de ene, dan probeert de app de andere.

---

## Bouwen (zonder Mac)

GitHub Actions (`.github/workflows/build.yml`) doet alles op een macOS-runner:

1. `swift test` voor de unit tests in `Core/` (favorieten, coördinaten, instellingen, foutadvies).
2. `scripts/fetch-idevice.sh` downloadt `idevice-xcframework-v0.1.68.zip`, controleert de SHA-256 en pakt de iOS-library uit naar `Vendor/idevice`.
3. XcodeGen maakt `LocSpoof.xcodeproj` uit `project.yml`.
4. `xcodebuild archive` met `CODE_SIGNING_ALLOWED=NO`, daarna wordt `Payload/` gezipt tot `LocSpoof.ipa` en geüpload als artifact.

## Projectstructuur

```
project.yml                 XcodeGen-projectdefinitie
App/Sources/                SwiftUI-app (schermen, sessie met idevice)
Core/                       Swift package met testbare logica + unit tests
scripts/fetch-idevice.sh    haalt idevice op in CI
.github/workflows/build.yml CI: tests + unsigned .ipa
```

## Licenties

- Deze app gebruikt **idevice** van Jackson Coxson onder de **MIT-licentie**. Zie [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- De Developer Disk Image-bestanden zijn van Apple en worden tijdens gebruik gedownload van
  [doronz88/DeveloperDiskImage](https://github.com/doronz88/DeveloperDiskImage); ze zitten niet in deze repository.
