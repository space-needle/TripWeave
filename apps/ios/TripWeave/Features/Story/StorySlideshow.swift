import SwiftUI

struct StorySlideshow: View {
  let trip: Trip
  let scenes: [StoryScene]
  let highlightsOnly: Bool
  let onExit: (StoryScene) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @State private var index: Int
  @State private var playing: Bool

  init(
    trip: Trip, scenes: [StoryScene], startingAt current: StoryScene, autoplay: Bool,
    highlightsOnly: Bool,
    onExit: @escaping (StoryScene) -> Void
  ) {
    self.trip = trip
    self.scenes = scenes
    self.highlightsOnly = highlightsOnly
    self.onExit = onExit
    self._index = State(
      initialValue: scenes.firstIndex(of: current)
        ?? scenes.firstIndex(where: { $0.dayID == current.dayID && $0.stopID == current.stopID })
        ?? scenes.firstIndex(where: { $0.dayID == current.dayID })
        ?? 0)
    self._playing = State(initialValue: autoplay && scenes.count > 1)
  }

  private var current: StoryScene { scenes[index] }
  private var day: StoryDay? { trip.days.first { $0.id == current.dayID } }
  private var stop: StoryStop? { day?.stops.first { $0.id == current.stopID } }

  var body: some View {
    VStack(spacing: 14) {
      HStack {
        Button("지도로 돌아가기", systemImage: "xmark") {
          onExit(current)
          dismiss()
        }
        .labelStyle(.iconOnly)
        Spacer()
        Text("\(index + 1) / \(scenes.count)")
          .monospacedDigit()
          .accessibilityIdentifier("slideshow-progress")
      }
      .font(.headline)
      .padding(.horizontal)

      Group {
        if let photo = trip.photo(in: current) {
          StoryPhotoImage(photo: photo, size: 1600, fit: true)
            .id(photo.id)
            .accessibilityLabel(photo.caption)
        } else {
          StoryMap(trip: trip, scene: current, highlightsOnly: highlightsOnly)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 32).onEnded { value in
          if abs(value.translation.width) > abs(value.translation.height) {
            step(value.translation.width < 0 ? 1 : -1)
          }
        })

      VStack(alignment: .leading, spacing: 5) {
        Text(trip.photo(in: current)?.caption ?? stop?.name ?? day?.title ?? trip.title)
          .font(.title2.bold())
          .accessibilityIdentifier("slideshow-title")
        if let day, let stop, let photo = trip.photo(in: current) {
          Text("\(day.title) · \(stop.name) · \(photo.time)").foregroundStyle(.secondary)
        } else if current == .overview, let summary = trip.summary {
          Text(summary).foregroundStyle(.secondary).lineLimit(3)
        } else if let day, stop != nil {
          Text(day.title).foregroundStyle(.secondary)
        }
        if trip.usesEstimatedTime == true {
          Text("시간대를 확인하지 못한 사진은 기기 시간대로 표시돼요.")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal)

      HStack(spacing: 28) {
        control("이전 장면", icon: "backward.end.fill") { step(-1) }
        control(playing ? "일시정지" : "재생", icon: playing ? "pause.fill" : "play.fill") {
          playing.toggle()
        }
        control("다음 장면", icon: "forward.end.fill") { step(1) }
      }
    }
    .padding(.vertical, 12)
    .background(.black)
    .preferredColorScheme(.dark)
    .task(id: Playback(index: index, playing: playing)) {
      guard playing, scenes.count > 1 else { return }
      do { try await Task.sleep(for: current.duration) } catch { return }
      step(1)
    }
    .onChange(of: scenePhase) { if scenePhase != .active { playing = false } }
  }

  private func step(_ offset: Int) {
    index = (index + offset + scenes.count) % scenes.count
  }

  private func control(_ label: LocalizedStringKey, icon: String, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Label(label, systemImage: icon)
        .labelStyle(.iconOnly)
        .font(.title2)
        .frame(width: 48, height: 48)
        .background(.white.opacity(0.15), in: .circle)
    }
    .buttonStyle(.plain)
  }

  private struct Playback: Equatable {
    let index: Int
    let playing: Bool
  }
}
