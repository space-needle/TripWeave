import SwiftUI

struct TripsModel {
  let trips: [Trip]

  init(store: any TripStore) {
    trips = store.trips().sorted { $0.start > $1.start }
  }
}

struct TripsView: View {
  let model: TripsModel
  let placeLookup: any PlaceLookup
  @Binding var language: AppLanguage

  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.openURL) private var openURL
  @AppStorage("onlinePlaceLookup") private var onlinePlaceLookup = false
  @State private var access = PhotoLibrary.Access.undecided
  @State private var found: [Trip] = []
  @State private var path: [Trip.ID] = []
  @State private var scan = 0
  @State private var scanning = false
  @State private var reconcile = false
  @State private var scanFailed = false
  @State private var checkingScope = false
  @State private var index = PhotoLibraryIndex(store: .standard)
  @State private var hasScanned = false
  @State private var edits: [Trip.ID: StoryEdit] = [:]
  @State private var editsLoaded = false
  @State private var editingTrip: EditorRoute?
  @State private var highlights: [Trip.ID: StoryHighlights] = [:]
  @State private var analyzing: AnalysisRun?
  @State private var visiblePhotoIDs = Set<String>()

  var body: some View {
    NavigationStack(path: $path) {
      List {
        Section("사진에서 찾은 여행") {
          libraryStatus
          if !checkingScope { ForEach(found) { trip in tripLink(trip) } }
        }
        if access.canRead {
          Section {
            Toggle("방문지 이름과 현지 시간 조회", isOn: $onlinePlaceLookup)
          } footer: {
            Text("켜면 여행을 열 때 방문지 좌표를 Apple에 보내 이름과 시간대를 확인해요. 조회 결과는 이 기기에 저장돼요.")
          }
        }
        if !model.trips.isEmpty {
          Section("샘플 여행") {
            ForEach(model.trips) { trip in tripLink(trip) }
          }
        }
      }
      .navigationTitle("TripWeave")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Menu {
            Picker("언어", selection: $language) {
              ForEach(AppLanguage.allCases, id: \.self) { option in
                Text(verbatim: option.name).tag(option)
              }
            }
            .pickerStyle(.inline)
          } label: {
            Label("언어", systemImage: "globe")
          }
          .accessibilityIdentifier("app-language")
        }
      }
      .navigationDestination(for: Trip.ID.self) { id in
        if checkingScope && found.contains(where: { $0.id == id }) {
          ProgressView("사진 접근 범위 확인 중")
        } else if let trip = (found + model.trips).first(where: { $0.id == id }) {
          TripStoryView(
            trip: display(trip), analyzingHighlights: analyzing?.tripID == id,
            enablePlaceLookup: onlinePlaceLookup ? nil : { onlinePlaceLookup = true },
            edit: { editingTrip = EditorRoute(id: id) }
          )
          .task(id: trip.days) { await analyze(trip) }
          .task(id: PlaceLookupRun(tripID: id, scan: scan, enabled: canLookUpPlaces)) {
            await resolvePlaces(for: trip)
          }
        }
      }
    }
    .sheet(item: $editingTrip) { route in
      if !checkingScope, let trip = (found + model.trips).first(where: { $0.id == route.id }) {
        StoryEditor(
          trip: language.story(trip), edit: edits[trip.id] ?? StoryEdit(),
          highlights: autoHighlights(for: trip),
          related: relatedEdits(for: trip)
        ) { draft in
          try save(draft, for: trip.id)
        }
      } else {
        ProgressView("사진 접근 범위 확인 중")
      }
    }
    .task { loadEdits() }
    .onChange(of: scenePhase, initial: true) {
      guard scenePhase == .active else { return }
      refresh(PhotoLibrary.access)
    }
    .task(id: access) {
      guard access.canRead else { return }
      for await _ in PhotoLibrary.changes() {
        guard !Task.isCancelled, scenePhase == .active else { continue }
        refresh(PhotoLibrary.access)
      }
    }
    .task(id: scan) {
      guard scan > 0 else { return }
      let expectedAccess = access
      do {
        if expectedAccess.canRead { try await Task.sleep(for: .milliseconds(150)) }
        let result = try await index.refresh(reconcile: reconcile)
        let trips = result.trips
        guard !Task.isCancelled else { return }
        guard expectedAccess == PhotoLibrary.access else {
          refresh(PhotoLibrary.access)
          return
        }
        if let id = path.first, !trips.contains(where: { $0.id == id }),
          !model.trips.contains(where: { $0.id == id })
        {
          path.removeAll()
        }
        updateFoundTrips(trips)
        visiblePhotoIDs = result.visiblePhotoIDs
        pruneInaccessibleReferences()
        if let route = editingTrip,
          !trips.contains(where: { $0.id == route.id }),
          !model.trips.contains(where: { $0.id == route.id })
        {
          editingTrip = nil
        }
        scanning = false
        checkingScope = false
        hasScanned = expectedAccess.canRead
      } catch is CancellationError {
        if !Task.isCancelled { refresh(PhotoLibrary.access) }
      } catch {
        guard !Task.isCancelled else { return }
        scanning = false
        scanFailed = true
        if checkingScope {
          path.removeAll()
          found = []
        }
        checkingScope = false
      }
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
        if scanFailed {
          Text("사진 변경 사항을 확인하지 못했어요. 다시 시도해 주세요.")
            .foregroundStyle(.secondary)
        }
        let title: LocalizedStringKey = scanFailed ? "다시 시도" : "사진 변경 확인"
        Button(title) { refresh(access, reconcile: true) }
      }
    }
  }

  private func settingsButton(_ title: LocalizedStringKey) -> some View {
    Button(title) {
      if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
  }

  private func refresh(_ current: PhotoLibrary.Access, reconcile: Bool = false) {
    let scopeChanged = access != current
    if scopeChanged || current == .limited { highlights = [:] }
    if !current.canRead {
      if let id = path.first, found.contains(where: { $0.id == id }) { path.removeAll() }
      found = []
      hasScanned = false
    }
    checkingScope = current == .limited || (scopeChanged && current.canRead)
    access = current
    scanning = current.canRead
    scanFailed = false
    self.reconcile = reconcile
    scan += 1
  }

  private func tripLink(_ base: Trip) -> some View {
    let edit = edits[base.id]
    let selection = highlights[base.id]
    let preferred = edit?.coverID ?? selection?.coverID
    let candidates = base.days.lazy.flatMap { $0.stops.lazy.flatMap(\.photos) }
    let photo =
      candidates.first { $0.id == preferred && edit?.choices[$0.id] != .exclude }
      ?? candidates.first {
        edit?.choices[$0.id] != .exclude
          && (edit?.choices[$0.id] == .include
            || (selection?.selected.contains($0.id) ?? $0.highlight))
      }
      ?? candidates.first { edit?.choices[$0.id] != .exclude }
    let title = edit.flatMap { $0.title.isEmpty ? nil : $0.title } ?? language.title(for: base)
    return NavigationLink(value: base.id) {
      VStack(alignment: .leading, spacing: 8) {
        if let photo {
          GeometryReader { proxy in
            StoryPhotoImage(photo: photo, size: 800)
              .frame(width: proxy.size.width, height: proxy.size.height)
              .clipped()
          }
          .frame(height: 180)
          .clipShape(.rect(cornerRadius: 14))
          .accessibilityHidden(true)
        }
        Text(title).font(.title3.bold())
        if let first = base.days.first, let last = base.days.last {
          let firstTitle = language.dayTitle(first)
          let lastTitle = language.dayTitle(last)
          Text(firstTitle == lastTitle ? firstTitle : "\(firstTitle) – \(lastTitle)")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        if base.discovery != nil {
          Text(
            "여행 사진 \(base.days.reduce(0) { count, day in count + day.stops.reduce(0) { $0 + $1.photos.count } })장"
          ).font(.footnote).foregroundStyle(.secondary)
        }
        if base.discovery?.confidence == .insufficientHistory {
          Text("생활권 정보가 부족한 후보").font(.footnote).foregroundStyle(.secondary)
        }
      }
      .padding(.vertical, 8)
    }
    .accessibilityIdentifier(base.discovery == nil ? "open-trip" : "open-discovered-trip")
  }

  private func autoHighlights(for trip: Trip) -> StoryHighlights? {
    guard trip.discovery != nil else { return nil }
    return highlights[trip.id] ?? .select(from: trip, measurements: [:], dailyLimit: 0)
  }

  private func display(_ trip: Trip) -> Trip {
    language.story(trip).applying(edits[trip.id], highlights: autoHighlights(for: trip))
  }

  private func analyze(_ trip: Trip) async {
    guard trip.discovery != nil, highlights[trip.id] == nil else { return }
    let run = AnalysisRun(tripID: trip.id)
    analyzing = run
    defer { if analyzing == run { analyzing = nil } }
    guard let result = await StoryHighlightAnalyzer.analyze(trip),
      !Task.isCancelled, !checkingScope,
      found.contains(where: { $0.id == trip.id && $0.days == trip.days })
    else { return }
    highlights[trip.id] = result
  }

  private var canLookUpPlaces: Bool {
    onlinePlaceLookup && scenePhase == .active && access.canRead && !scanning && !checkingScope
  }

  private func resolvePlaces(for trip: Trip) async {
    guard trip.discovery != nil, canLookUpPlaces else { return }
    let expectedAccess = access
    let expectedScan = scan
    let points = await index.unresolvedPlaces(for: trip.id)
    var places: [StoryPoint: ResolvedPlace] = [:]
    for (offset, point) in points.enumerated() {
      do {
        if offset > 0 { try await Task.sleep(for: .seconds(1)) }
        guard !Task.isCancelled, canLookUpPlaces, expectedScan == scan,
          expectedAccess == PhotoLibrary.access
        else { return }
        if let place = try await placeLookup.resolve(point) { places[point] = place }
      } catch {
        // Back off on service or network failure. Opening the trip again can retry missed stops.
        break
      }
    }
    guard !Task.isCancelled, canLookUpPlaces, expectedScan == scan,
      let updated = try? await index.savePlaces(places, for: trip.id, access: expectedAccess),
      !Task.isCancelled, canLookUpPlaces, expectedScan == scan
    else { return }
    updateFoundTrips(updated)
  }

  private func updateFoundTrips(_ updated: [Trip]) {
    let previous = Dictionary(uniqueKeysWithValues: found.map { ($0.id, $0.days) })
    let unchanged = Set(updated.filter { previous[$0.id] == $0.days }.map(\.id))
    highlights = highlights.filter { unchanged.contains($0.key) }
    found = updated
  }

  private func loadEdits() {
    guard !editsLoaded, let saved = try? PhotoIndexStore.standard.loadStoryEdits() else { return }
    edits = saved
    editsLoaded = true
    if hasScanned || access == .denied || access == .restricted {
      pruneInaccessibleReferences()
    }
  }

  private func save(_ draft: StoryEdit, for id: Trip.ID) throws {
    guard editsLoaded, !checkingScope,
      let trip = (found + model.trips).first(where: { $0.id == id })
    else { throw CocoaError(.fileWriteUnknown) }
    var updated = draft
    updated.anchors.formUnion(trip.photoIDs)
    updated.keepOnly(visiblePhotoIDs.union(model.trips.flatMap(\.photoIDs)))
    var next = edits
    next[id] = updated.isEmpty ? nil : updated
    try PhotoIndexStore.standard.saveStoryEdits(next)
    edits = next
  }

  private func pruneInaccessibleReferences() {
    guard editsLoaded, !edits.isEmpty else { return }
    let allowed = visiblePhotoIDs.union(model.trips.flatMap(\.photoIDs))
    var next = edits.mapValues { edit in
      var safe = edit
      safe.keepOnly(allowed)
      return safe
    }
    next = next.filter { !$0.value.isEmpty }
    guard next != edits else { return }
    // In-memory edits must stop referencing inaccessible photos even if writing fails.
    edits = next
    try? PhotoIndexStore.standard.saveStoryEdits(next)
  }

  private func relatedEdits(for trip: Trip) -> [StoryEdit] {
    let ids = trip.photoIDs
    return edits.keys.sorted { $0.uuidString < $1.uuidString }.compactMap { id in
      guard id != trip.id, let edit = edits[id], !edit.anchors.isDisjoint(with: ids) else {
        return nil
      }
      return edit
    }
  }

  private struct PlaceLookupRun: Equatable {
    let tripID: Trip.ID
    let scan: Int
    let enabled: Bool
  }

  private struct AnalysisRun: Equatable {
    let tripID: Trip.ID
    let id = UUID()
  }

  private struct EditorRoute: Identifiable {
    let id: Trip.ID
  }

}
