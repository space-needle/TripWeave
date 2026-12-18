import SwiftUI

struct TripsModel {
  let trips: [Trip]

  init(store: any TripStore) {
    trips = store.trips().sorted { $0.start > $1.start }
  }
}

struct TripsView: View {
  let model: TripsModel

  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.openURL) private var openURL
  @State private var access = PhotoLibrary.Access.undecided
  @State private var found: [Trip] = []
  @State private var path: [Trip.ID] = []
  @State private var scan = 0
  @State private var scanning = false
  @State private var hasScanned = false

  var body: some View {
    NavigationStack(path: $path) {
      List {
        Section("사진에서 찾은 여행") {
          libraryStatus
          ForEach(found) { trip in tripLink(trip) }
        }
        if !model.trips.isEmpty {
          Section("샘플 여행") {
            ForEach(model.trips) { trip in tripLink(trip) }
          }
        }
      }
      .navigationTitle("TripWeave")
      .navigationDestination(for: Trip.ID.self) { id in
        if let trip = (found + model.trips).first(where: { $0.id == id }) {
          TripStoryView(trip: trip)
        }
      }
    }
    .onChange(of: scenePhase, initial: true) {
      guard scenePhase == .active else { return }
      let current = PhotoLibrary.access
      if access != current || current == .limited {
        refresh(current)
      }
    }
    .task(id: scan) {
      guard scan > 0, access.canRead else { return }
      let trips = await PhotoLibrary.discoverTrips()
      guard !Task.isCancelled, access == PhotoLibrary.access else { return }
      found = trips
      scanning = false
      hasScanned = true
    }
  }

  @ViewBuilder
  private var libraryStatus: some View {
    switch access {
    case .undecided:
      VStack(alignment: .leading, spacing: 10) {
        Text("촬영 시간과 위치를 기기에서 분석해 여행을 찾아요. 사진은 업로드되지 않아요. 지도는 Apple 지도를 사용해요.")
          .foregroundStyle(.secondary)
        Button("사진 접근 허용") {
          Task {
            await PhotoLibrary.requestAccess()
            let current = PhotoLibrary.access
            if current != access { refresh(current) }
          }
        }
      }
    case .denied:
      Text("여행을 찾으려면 설정에서 사진 접근을 허용해 주세요.")
      settingsButton("설정 열기")
    case .restricted:
      Text("이 기기에서는 사진 보관함에 접근할 수 없어요.")
    case .full, .limited:
      if access == .limited {
        Text("선택한 사진만 분석해요. 설정에서 접근할 사진을 바꿀 수 있어요.")
          .foregroundStyle(.secondary)
        settingsButton("사진 접근 설정")
      }
      if scanning {
        ProgressView("촬영 시간과 위치로 여행 찾는 중")
      } else {
        if hasScanned && found.isEmpty {
          Text("아직 여행 후보를 찾지 못했어요. 촬영 시간과 위치가 기록된 사진이 필요해요.")
            .foregroundStyle(.secondary)
        }
        Button("여행 다시 찾기") { refresh(access) }
      }
    }
  }

  private func settingsButton(_ title: String) -> some View {
    Button(title) {
      if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
  }

  private func refresh(_ current: PhotoLibrary.Access) {
    if let id = path.first, found.contains(where: { $0.id == id }) { path.removeAll() }
    found = []
    access = current
    hasScanned = false
    scanning = current.canRead
    scan += 1
  }

  private func tripLink(_ trip: Trip) -> some View {
    NavigationLink(value: trip.id) {
      VStack(alignment: .leading, spacing: 8) {
        if let photo = trip.days.first?.stops.first?.photos.first {
          GeometryReader { proxy in
            StoryPhotoImage(photo: photo, size: 800)
              .frame(width: proxy.size.width, height: proxy.size.height)
              .clipped()
          }
          .frame(height: 180)
          .clipShape(.rect(cornerRadius: 14))
          .accessibilityHidden(true)
        }
        Text(trip.title).font(.title3.bold())
        if let first = trip.days.first, let last = trip.days.last {
          Text(first.title == last.title ? first.title : "\(first.title) – \(last.title)")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        if trip.discovery?.confidence == .insufficientHistory {
          Text("생활권 정보가 부족한 후보").font(.footnote).foregroundStyle(.secondary)
        }
      }
      .padding(.vertical, 8)
    }
    .accessibilityIdentifier(trip.discovery == nil ? "open-trip" : "open-discovered-trip")
  }
}
