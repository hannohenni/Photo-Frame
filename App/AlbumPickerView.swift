import SwiftUI

struct AlbumPickerView: View {
  var settings: AppSettings
  var photoManager: PhotoLibraryManager
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Group {
      if photoManager.albums.isEmpty {
        ProgressView("Loading albums…")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        List(photoManager.albums) { album in
          Button {
            settings.selectedAlbumID = album.id == "all_photos" ? nil : album.id
            settings.selectedAlbumTitle = album.title
            dismiss()
          } label: {
            HStack(spacing: 12) {
              Image(systemName: album.isShared ? "person.2.circle.fill" : "photo.fill.on.rectangle.fill")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 32)
              VStack(alignment: .leading, spacing: 2) {
                Text(album.title)
                  .foregroundStyle(.primary)
                  .font(.body)
                Text("\(album.count) photo\(album.count == 1 ? "" : "s")")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              Spacer()
              if isSelected(album) {
                Image(systemName: "checkmark")
                  .foregroundStyle(.tint)
                  .fontWeight(.semibold)
              }
            }
            .padding(.vertical, 4)
          }
        }
      }
    }
    .navigationTitle("Choose Album")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func isSelected(_ album: AlbumInfo) -> Bool {
    if album.id == "all_photos" {
      return settings.selectedAlbumID == nil
    }
    return album.id == settings.selectedAlbumID
  }
}
