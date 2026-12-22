import SwiftUI

struct StoryEditor: View {
  let trip: Trip
  let highlights: StoryHighlights?
  let related: [StoryEdit]
  let save: (StoryEdit) throws -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var draft: StoryEdit
  @State private var failure = false
  @State private var editMode = EditMode.inactive

  init(
    trip: Trip, edit: StoryEdit, highlights: StoryHighlights?, related: [StoryEdit],
    save: @escaping (StoryEdit) throws -> Void
  ) {
    self.trip = trip
    self.highlights = highlights
    self.related = related
    self.save = save
    self._draft = State(initialValue: edit)
  }

  var body: some View {
    NavigationStack {
      List {
        Section("여행 정보") {
          TextField(trip.title, text: $draft.title)
            .accessibilityLabel("여행 제목")
            .accessibilityIdentifier("story-edit-title")
          TextField("여행 설명", text: $draft.summary, axis: .vertical)
            .lineLimit(2...5)
            .accessibilityIdentifier("story-edit-summary")
          if draft.coverID != nil {
            Button("자동 표지로 되돌리기") { draft.coverID = nil }
          }
        }
        if !related.isEmpty {
          Section {
            ForEach(Array(related.enumerated()), id: \.offset) { index, edit in
              let title: LocalizedStringKey =
                edit.title.isEmpty
                ? "이전 편집 \(index + 1) 가져오기" : "\(edit.title) 편집 가져오기"
              Button(title) {
                var imported = edit
                imported.keepOnly(trip.photoIDs)
                draft = imported
              }
            }
          } header: {
            Text("사진이 겹치는 이전 여행")
          } footer: {
            Text("가져온 편집을 확인한 뒤 저장하세요.")
          }
        }
        ForEach(trip.days) { day in
          ForEach(day.stops) { stop in
            let photos = draft.ordered(stop.photos)
            Section {
              ForEach(photos) { photo in photoRow(photo) }
                .onMove { offsets, destination in
                  var reordered = photos
                  reordered.move(fromOffsets: offsets, toOffset: destination)
                  draft.replaceOrder(with: reordered)
                }
            } header: {
              Text("\(day.title) · \(stop.name)")
            }
          }
        }
      }
      .scrollDismissesKeyboard(.immediately)
      .navigationTitle("스토리 편집")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("취소") { dismiss() }
        }
        ToolbarItemGroup(placement: .confirmationAction) {
          let title: LocalizedStringKey = editMode.isEditing ? "완료" : "순서 변경"
          let label: LocalizedStringKey = editMode.isEditing ? "완료" : "사진 순서 편집"
          Button(title) {
            withAnimation { editMode = editMode.isEditing ? .inactive : .active }
          }
          .accessibilityLabel(label)
          Button("저장") { saveDraft() }.accessibilityIdentifier("save-story-edit")
        }
      }
      .environment(\.editMode, $editMode)
      .alert("편집을 저장할 수 없어요", isPresented: $failure) {
        Button("확인", role: .cancel) {}
      } message: {
        Text("잠시 후 다시 시도해 주세요. 편집 내용은 이 화면에 남아 있어요.")
      }
    }
  }

  private func photoRow(_ photo: StoryPhoto) -> some View {
    let choice = draft.choices[photo.id] ?? .automatic
    let automatic = highlights?.selected.contains(photo.id) ?? photo.highlight
    return HStack(spacing: 12) {
      StoryPhotoImage(photo: photo, size: 180)
        .frame(width: 58, height: 46)
        .clipShape(.rect(cornerRadius: 7))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(photo.caption).font(.subheadline)
        Text(status(for: photo, choice: choice, automatic: automatic))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      Menu {
        Button("자동 선별", systemImage: "sparkles") { draft.choose(.automatic, for: photo.id) }
        Button("하이라이트에 포함", systemImage: "plus.circle") { draft.choose(.include, for: photo.id) }
        Button("스토리에서 제외", systemImage: "minus.circle") { draft.choose(.exclude, for: photo.id) }
        Button("표지로 사용", systemImage: "photo") {
          if choice == .exclude { draft.choose(.include, for: photo.id) }
          draft.coverID = photo.id
        }
        if draft.coverID == photo.id {
          Button("자동 표지로 되돌리기", systemImage: "arrow.uturn.backward") { draft.coverID = nil }
        }
      } label: {
        Image(systemName: "ellipsis.circle").font(.title3)
          .frame(minWidth: 44, minHeight: 44)
      }
      .accessibilityLabel("\(photo.caption) 설정")
      .accessibilityIdentifier(
        photo.source == .bundle ? "edit-photo-\(photo.id)" : "edit-library-photo"
      )
      .buttonStyle(.borderless)
    }
  }

  private func status(for photo: StoryPhoto, choice: StoryEdit.Choice, automatic: Bool)
    -> LocalizedStringKey
  {
    if draft.coverID == photo.id { return "표지 · 하이라이트" }
    switch choice {
    case .include: return "하이라이트 · 직접 선택"
    case .exclude: return "스토리에서 제외됨"
    case .automatic:
      if automatic { return "하이라이트 · 자동 선별" }
      return highlights?.duplicateIDs.contains(photo.id) == true ? "비슷한 사진" : "전체 사진"
    }
  }

  private func saveDraft() {
    draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
    draft.summary = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
    do {
      try save(draft)
      dismiss()
    } catch {
      failure = true
    }
  }
}
