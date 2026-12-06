import SwiftUI
import MapKit
import LocSpoofCore

struct MapScreen: View {
    @EnvironmentObject private var model: AppModel

    @State private var position: MapCameraPosition = .automatic
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var isSearching = false
    @State private var searchMessage: String?
    @State private var showSaveFavorite = false
    @State private var favoriteName = ""
    @State private var favoriteError: String?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                MapReader { proxy in
                    Map(position: $position) {
                        if let selected = model.selectedCoordinate {
                            Marker("Gekozen punt", systemImage: "mappin", coordinate: selected.clCoordinate)
                                .tint(.blue)
                        }
                        if let active = model.snapshot.activeLocation {
                            Marker("Nep-locatie", systemImage: "location.fill", coordinate: active.clCoordinate)
                                .tint(.red)
                        }
                    }
                    .mapControls {
                        MapCompass()
                        MapScaleView()
                    }
                    .onTapGesture { point in
                        guard let tapped = proxy.convert(point, from: .local),
                              let coordinate = Coordinate(latitude: tapped.latitude, longitude: tapped.longitude) else { return }
                        model.selectedCoordinate = coordinate
                        results = []
                        searchMessage = nil
                    }
                }

                if !results.isEmpty || searchMessage != nil || isSearching {
                    searchOverlay
                }
            }
            .safeAreaInset(edge: .bottom) { controls }
            .navigationTitle("Kaart")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Adres, plaats of \"52.37, 4.89\"")
            .onSubmit(of: .search) { runSearch() }
            .onChange(of: query) { _, newValue in
                if newValue.isEmpty {
                    results = []
                    searchMessage = nil
                }
            }
            .onChange(of: model.focusRequest) { _, request in
                if let request { focus(on: request.coordinate) }
            }
            .alert("Favoriet opslaan", isPresented: $showSaveFavorite) {
                TextField("Naam", text: $favoriteName)
                Button("Opslaan") { saveFavorite() }
                Button("Annuleren", role: .cancel) {}
            } message: {
                Text(model.selectedCoordinate?.formatted ?? "")
            }
            .alert("Niet opgeslagen", isPresented: Binding(
                get: { favoriteError != nil },
                set: { if !$0 { favoriteError = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(favoriteError ?? "")
            }
        }
    }

    private var searchOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSearching {
                ProgressView("Zoeken…").padding()
            } else if let searchMessage {
                Text(searchMessage).padding()
            } else {
                List(results, id: \.self) { item in
                    Button {
                        if let coordinate = Coordinate(latitude: item.placemark.coordinate.latitude,
                                                       longitude: item.placemark.coordinate.longitude) {
                            select(coordinate)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name ?? "Onbekende plek").foregroundStyle(.primary)
                            if let subtitle = item.placemark.title, subtitle != item.name {
                                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .frame(maxHeight: 280)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var controls: some View {
        VStack(spacing: 10) {
            Group {
                if let selected = model.selectedCoordinate {
                    Text("Gekozen: \(selected.formatted)")
                } else {
                    Text("Tik op de kaart of zoek een adres.")
                }
            }
            .font(.footnote.monospacedDigit())
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                Button {
                    model.setLocation()
                } label: {
                    Label("Zet locatie", systemImage: "location.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.selectedCoordinate == nil || model.isBusy)

                Button(role: .destructive) {
                    model.restoreRealLocation()
                } label: {
                    Label("Echte locatie herstellen", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.isBusy)
            }

            Button {
                favoriteName = ""
                showSaveFavorite = true
            } label: {
                Label("Bewaar als favoriet", systemImage: "star")
            }
            .disabled(model.selectedCoordinate == nil)
        }
        .padding()
        .background(.regularMaterial)
    }

    private func runSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        // Typed coordinates are used directly.
        if let coordinate = Coordinate.parse(text) {
            select(coordinate)
            return
        }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        isSearching = true
        searchMessage = nil
        results = []
        MKLocalSearch(request: request).start { response, error in
            isSearching = false
            let items = response?.mapItems ?? []
            if items.isEmpty {
                searchMessage = error == nil
                    ? "Niets gevonden voor \"\(text)\"."
                    : "Zoeken mislukt. Controleer je internetverbinding en probeer het opnieuw."
            } else {
                results = Array(items.prefix(10))
            }
        }
    }

    private func select(_ coordinate: Coordinate) {
        model.selectedCoordinate = coordinate
        results = []
        searchMessage = nil
        focus(on: coordinate)
    }

    private func focus(on coordinate: Coordinate) {
        withAnimation {
            position = .region(MKCoordinateRegion(
                center: coordinate.clCoordinate, latitudinalMeters: 1500, longitudinalMeters: 1500))
        }
    }

    private func saveFavorite() {
        do {
            try model.addFavorite(named: favoriteName)
        } catch {
            favoriteError = error.localizedDescription
        }
    }
}
