import SwiftUI
import LocSpoofCore

struct FavoritesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.favorites) { favorite in
                    Button {
                        model.choose(favorite)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(favorite.name).foregroundStyle(.primary)
                            Text(favorite.coordinate.formatted)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    model.deleteFavorites(at: offsets)
                }
            }
            .overlay {
                if model.favorites.isEmpty {
                    ContentUnavailableView(
                        "Nog geen favorieten",
                        systemImage: "star",
                        description: Text("Kies een punt op de kaart en tik op \"Bewaar als favoriet\"."))
                }
            }
            .navigationTitle("Favorieten")
            .toolbar {
                if !model.favorites.isEmpty {
                    EditButton()
                }
            }
        }
    }
}
