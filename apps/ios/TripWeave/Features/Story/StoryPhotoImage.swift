import SwiftUI

struct StoryPhotoImage: View {
  let photo: StoryPhoto
  var size: CGFloat = 350
  var fit = false
  var showsPlaceholder = true

  @State private var image: UIImage?

  var body: some View {
    Group {
      if photo.source == .bundle {
        rendered(Image(photo.id))
      } else if let image {
        rendered(Image(uiImage: image))
          .accessibilityIdentifier("local-photo-preview")
      } else if showsPlaceholder {
        Image(systemName: "photo")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .foregroundStyle(.secondary)
          .background(.quaternary)
          .accessibilityLabel("기기에서 사진을 불러올 수 없음")
      }
    }
    .task(id: photo) {
      image = nil
      guard photo.source == .photoLibrary else { return }
      for await result in PhotoLibrary.images(for: photo.id, size: size) {
        if Task.isCancelled { return }
        if let result { image = result }
      }
    }
  }

  private func rendered(_ image: Image) -> some View {
    image.resizable().aspectRatio(contentMode: fit ? .fit : .fill)
  }
}
