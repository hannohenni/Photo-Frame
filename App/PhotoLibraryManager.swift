import Photos
import UIKit

struct AlbumInfo: Identifiable {
  let id: String
  let title: String
  let count: Int
  let isShared: Bool
  let collection: PHAssetCollection?
}

@Observable
class PhotoLibraryManager {
  var authorizationStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
  var albums: [AlbumInfo] = []

  func requestAuthorization() async {
    let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    await MainActor.run { authorizationStatus = status }
    if status == .authorized || status == .limited {
      await loadAlbums()
    }
  }

  func loadAlbums() async {
    var list: [AlbumInfo] = []

    let allResult = PHAsset.fetchAssets(with: .image, options: nil)
    list.append(AlbumInfo(id: "all_photos", title: "All Photos", count: allResult.count, isShared: false, collection: nil))

    let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
    userAlbums.enumerateObjects { collection, _, _ in
      let assets = PHAsset.fetchAssets(in: collection, options: nil)
      guard assets.count > 0 else { return }
      let isShared = collection.assetCollectionSubtype == .albumCloudShared
      list.append(AlbumInfo(
        id: collection.localIdentifier,
        title: collection.localizedTitle ?? "Album",
        count: assets.count,
        isShared: isShared,
        collection: collection
      ))
    }

    await MainActor.run { albums = list }
  }

  func loadPhotos(albumID: String?, count: Int = 60) async -> [UIImage] {
    let fetchResult: PHFetchResult<PHAsset>

    let imageOnlyOpts = PHFetchOptions()
    imageOnlyOpts.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)

    if let id = albumID, let collection = albums.first(where: { $0.id == id })?.collection {
      fetchResult = PHAsset.fetchAssets(in: collection, options: imageOnlyOpts)
    } else {
      imageOnlyOpts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
      fetchResult = PHAsset.fetchAssets(with: .image, options: imageOnlyOpts)
    }

    let total = fetchResult.count
    guard total > 0 else { return [] }

    var indices = Array(0..<total).shuffled()
    if indices.count > count { indices = Array(indices.prefix(count)) }

    let manager = PHImageManager.default()
    let options = PHImageRequestOptions()
    options.isSynchronous = true
    options.deliveryMode = .highQualityFormat
    options.resizeMode = .exact

    let scale = await MainActor.run { UIScreen.main.scale }
    let screenSize = await MainActor.run { UIScreen.main.bounds.size }
    let targetSize = CGSize(
      width: screenSize.width * scale,
      height: screenSize.height * scale
    )

    var images: [UIImage] = []
    for idx in indices {
      let asset = fetchResult.object(at: idx)
      manager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFill, options: options) { image, _ in
        if let image { images.append(image) }
      }
    }
    return images
  }
}
