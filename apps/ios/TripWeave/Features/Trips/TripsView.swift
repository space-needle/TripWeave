import SwiftUI

struct TripsModel {
  let trips: [Trip]

  init(store: any TripStore) {
    trips = store.trips().sorted { $0.start > $1.start }
  }
}

struct TripsView: View {
  let model: TripsModel

  var body: some View {
    NavigationStack {
      List(model.trips) { trip in
        VStack(alignment: .leading) {
          Text(trip.title).font(.headline)
          Text(trip.start, style: .date).foregroundStyle(.secondary)
        }
      }
      .overlay {
        if model.trips.isEmpty {
          ContentUnavailableView {
            Label("아직 여행이 없어요", systemImage: "map")
              .foregroundStyle(.teal)
          } description: {
            Text("사진에서 찾은 여행이 여기에 표시됩니다.")
          }
          .accessibilityIdentifier("trips.empty")
        }
      }
      .navigationTitle("TripWeave")
    }
  }
}
