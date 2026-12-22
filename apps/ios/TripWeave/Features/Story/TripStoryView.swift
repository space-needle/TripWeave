import SwiftUI

struct TripStoryView: View {
  let trip: Trip
  let analyzingHighlights: Bool
  let enablePlaceLookup: (() -> Void)?
  let edit: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var selection = StoryScene.overview
  @State private var highlightsOnly = true
  @State private var playback: Playback?
  @State private var completedScene: CompletedScene?
  @State private var mapPlaying = false
  @State private var cameraRequest = 0

  private var scenes: [StoryScene] { trip.scenes(highlightsOnly: highlightsOnly) }
  private var photos: [StoryScene] { scenes.filter { $0.photoID != nil } }
  private var day: StoryDay? { trip.days.first { $0.id == selection.dayID } }

  var body: some View {
    Group {
      if verticalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize {
        ScrollView { storyContent(mapHeight: 300) }
      } else {
        storyContent(mapHeight: nil)
      }
    }
    .navigationTitle(trip.title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("편집", systemImage: "pencil", action: edit)
          .accessibilityIdentifier("edit-story")
      }
    }
    .fullScreenCover(
      item: $playback,
      onDismiss: {
        if let completed = completedScene {
          selection = trip.restoring(completed.scene, from: completed.source)
          completedScene = nil
        }
      }
    ) { session in
      StorySlideshow(
        trip: session.trip, scenes: session.trip.scenes(highlightsOnly: session.highlightsOnly),
        startingAt: session.initial, autoplay: !reduceMotion, highlightsOnly: session.highlightsOnly
      ) { scene in
        completedScene = CompletedScene(scene: scene, source: session.trip)
      }
    }
    .onChange(of: trip) { previous, updated in
      selection = updated.restoring(selection, from: previous)
      if let photo = updated.photo(in: selection), highlightsOnly, !photo.highlight,
        let dayID = selection.dayID
      {
        selection = .day(dayID)
      }
      if let playback, !playback.trip.photoIDs.isSubset(of: updated.photoIDs) {
        self.playback = nil
      }
    }
    .task(
      id: MapPlayback(playing: mapPlaying, selection: selection, highlightsOnly: highlightsOnly)
    ) {
      guard mapPlaying else { return }
      do { try await Task.sleep(for: .seconds(5)) } catch { return }
      advanceMap()
    }
    .onChange(of: scenePhase) { if scenePhase != .active { mapPlaying = false } }
  }

  private func storyContent(mapHeight: CGFloat?) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      if let summary = trip.summary {
        Text(summary)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .padding(.horizontal, 12)
          .accessibilityIdentifier("story-summary")
      }
      if trip.usesEstimatedTime == true {
        VStack(alignment: .leading, spacing: 4) {
          Text("시간대를 확인하지 못한 사진은 기기 시간대로 표시돼요.")
            .foregroundStyle(.secondary)
          if let enablePlaceLookup {
            Button("방문지 이름과 현지 시간 조회", action: enablePlaceLookup)
            Text("조회할 때 방문지 좌표가 Apple에 전달돼요.")
              .foregroundStyle(.secondary)
          }
        }
        .font(.footnote)
        .padding(.horizontal, 12)
      }
      if analyzingHighlights {
        ProgressView("하이라이트 고르는 중")
          .font(.footnote)
          .padding(.horizontal, 12)
      }
      ScrollView(.horizontal) {
        HStack(spacing: 6) {
          dayButton(Text("전체"), scene: .overview)
          ForEach(trip.days) { day in dayButton(Text(verbatim: day.title), scene: .day(day.id)) }
        }
        .padding(.horizontal, 12)
      }
      .scrollIndicators(.hidden)
      .fixedSize(horizontal: false, vertical: true)

      StoryMap(
        trip: trip, scene: selection, highlightsOnly: highlightsOnly, cameraRequest: cameraRequest
      ) { choose($0) }
      .frame(maxWidth: .infinity)
      .frame(minHeight: 180, maxHeight: .infinity)
      .frame(height: mapHeight)
      .accessibilityIdentifier("story-map")

      VStack(alignment: .leading, spacing: 4) {
        gallery
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 8) {
            photoFilter
            playbackControls
          }
          VStack(alignment: .trailing, spacing: 4) {
            photoFilter
            playbackControls
          }
        }
        .padding(.horizontal, 12)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var photoFilter: some View {
    Picker("사진 범위", selection: $highlightsOnly) {
      Text("하이라이트").tag(true)
      Text("전체 사진").tag(false)
    }
    .pickerStyle(.segmented)
    .frame(minWidth: 180)
    .onChange(of: highlightsOnly) {
      if let photoID = selection.photoID,
        !galleryPhotos.contains(where: { $0.photoID == photoID }),
        let dayID = selection.dayID, let stopID = selection.stopID
      {
        selection = .stop(day: dayID, stop: stopID)
      }
    }
  }

  private var playbackControls: some View {
    HStack(spacing: 6) {
      Button {
        mapPlaying.toggle()
        if mapPlaying { advanceMap() }
      } label: {
        let title: LocalizedStringKey = mapPlaying ? "일시정지" : "지도 재생"
        Label(title, systemImage: mapPlaying ? "pause" : "play")
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .foregroundStyle(Color.teal)
      .disabled(photos.isEmpty)

      Button {
        mapPlaying = false
        playback = Playback(trip: trip, initial: selection, highlightsOnly: highlightsOnly)
      } label: {
        Label("슬라이드쇼", systemImage: "play.rectangle")
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
          .foregroundStyle(.white)
          .background(.teal, in: .rect(cornerRadius: 10))
      }
      .buttonStyle(.plain)
      .disabled(scenes.isEmpty)
    }
    .fixedSize()
  }

  private var gallery: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let day, !day.stops.isEmpty {
        ScrollView(.horizontal) {
          HStack(spacing: 6) {
            ForEach(day.stops) { stop in
              Button(stop.name) { choose(.stop(day: day.id, stop: stop.id)) }
                .buttonStyle(.bordered)
                .tint(selection.stopID == stop.id ? .teal : .secondary)
            }
          }
          .padding(.horizontal, 12)
        }
        .scrollIndicators(.hidden)
        .fixedSize(horizontal: false, vertical: true)
      }
      if !visiblePhotos.isEmpty {
        ScrollViewReader { proxy in
          ScrollView(.horizontal) {
            LazyHStack(spacing: 6) {
              ForEach(visiblePhotos, id: \.photoID) { scene in
                if let photo = trip.photo(in: scene) {
                  Button {
                    choose(scene)
                  } label: {
                    StoryPhotoImage(photo: photo)
                      .frame(width: 96, height: 60)
                      .clipShape(.rect(cornerRadius: 8))
                      .overlay {
                        RoundedRectangle(cornerRadius: 8)
                          .strokeBorder(selection == scene ? Color.teal : .clear, lineWidth: 3)
                      }
                  }
                  .buttonStyle(.plain)
                  .accessibilityLabel(photo.caption)
                  .accessibilityIdentifier(
                    photo.source == .bundle ? "photo-\(photo.id)" : "library-photo"
                  )
                  .id(photo.id)
                  .accessibilityAddTraits(selection == scene ? .isSelected : [])
                }
              }
            }
            .padding(.horizontal, 12)
          }
          .scrollIndicators(.hidden)
          .frame(height: 60)
          .onChange(of: selection, initial: true) {
            if let photoID = selection.photoID { proxy.scrollTo(photoID, anchor: .center) }
          }
        }
      } else {
        let message: LocalizedStringKey = highlightsOnly ? "표시할 하이라이트가 없어요." : "표시할 사진이 없어요."
        Text(message)
          .font(.footnote)
          .foregroundStyle(.secondary)
          .padding(.horizontal, 12)
      }
      if let photo = trip.photo(in: selection) {
        Text(photo.source == .photoLibrary ? photo.caption : "\(photo.time) · \(photo.caption)")
          .font(.footnote)
          .padding(.horizontal, 12)
          .accessibilityIdentifier("selected-photo-caption")
        if photo.isExcluded {
          Text("스토리에서 제외됨 · 편집에서 복구 가능")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
        }
      }
    }
  }

  private var galleryPhotos: [StoryScene] {
    trip.scenes(highlightsOnly: highlightsOnly, includeExcluded: true).filter { $0.photoID != nil }
  }

  private var visiblePhotos: [StoryScene] {
    galleryPhotos.filter { photo in
      (selection.dayID == nil || photo.dayID == selection.dayID)
        && (selection.stopID == nil || photo.stopID == selection.stopID)
    }
  }

  private func dayButton(_ title: Text, scene: StoryScene) -> some View {
    Button {
      choose(scene)
    } label: {
      title
    }
    .buttonStyle(.bordered)
    .tint(selection.dayID == scene.dayID ? .teal : .secondary)
    .accessibilityIdentifier("select-\(scene.dayID ?? "overview")")
    .accessibilityAddTraits(selection.dayID == scene.dayID ? .isSelected : [])
  }

  private func choose(_ scene: StoryScene) {
    mapPlaying = false
    selection = scene
    cameraRequest += 1
  }

  private func advanceMap() {
    guard !photos.isEmpty else { return }
    let current = photos.firstIndex(of: selection)
    selection =
      current.map { photos[($0 + 1) % photos.count] }
      ?? visiblePhotos.first(where: { photos.contains($0) }) ?? photos[0]
  }
}

private struct MapPlayback: Equatable {
  let playing: Bool
  let selection: StoryScene
  let highlightsOnly: Bool
}

extension Trip {
  func photo(in scene: StoryScene) -> StoryPhoto? {
    days.first { $0.id == scene.dayID }?.stops.first { $0.id == scene.stopID }?.photos.first {
      $0.id == scene.photoID
    }
  }
}

private struct Playback: Identifiable {
  let trip: Trip
  let initial: StoryScene
  let highlightsOnly: Bool
  var id: UUID { trip.id }
}

private struct CompletedScene {
  let scene: StoryScene
  let source: Trip
}
