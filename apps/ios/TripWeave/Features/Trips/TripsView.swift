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
        NavigationLink {
          TripStoryView(trip: trip)
        } label: {
          VStack(alignment: .leading, spacing: 8) {
            if let photo = trip.days.first?.stops.first?.photos.first {
              GeometryReader { proxy in
                Image(photo.id).resizable().scaledToFill()
                  .frame(width: proxy.size.width, height: proxy.size.height)
                  .clipped()
              }
              .frame(height: 180)
              .clipShape(.rect(cornerRadius: 14))
              .accessibilityHidden(true)
            }
            Text(trip.title).font(.title3.bold())
            if let first = trip.days.first, let last = trip.days.last {
              Text("샘플 여행 · \(first.title) – \(last.title)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
          }
          .padding(.vertical, 8)
        }
        .accessibilityIdentifier("open-trip")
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
