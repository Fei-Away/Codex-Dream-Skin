import Foundation
import CoreGraphics
import ImageIO
import Darwin

public struct ThemeArtwork {
  public let image: CGImage
  public let filename: String
  public let pixelWidth: Int
  public let pixelHeight: Int
}

public final class ThemeArtworkLoader: @unchecked Sendable {
  private final class CachedArtwork {
    let artwork: ThemeArtwork?
    init(_ artwork: ThemeArtwork?) { self.artwork = artwork }
  }

  private let themesRoot: URL
  private let lock = NSLock()
  private let images = NSCache<NSString, CachedArtwork>()
  private var configurations: [String: (identity: String, image: String)] = [:]
  public static let thumbnailPixelSize = 1024
  public static let maximumImageBytes = 10 * 1024 * 1024

  public init(themesRoot: URL) {
    self.themesRoot = themesRoot
    images.totalCostLimit = 48 * 1024 * 1024
    images.countLimit = 64
  }

  public func artwork(for themeID: String) -> ThemeArtwork? {
    lock.lock()
    defer { lock.unlock() }
    guard themesRoot.isFileURL,
          themeID.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"#, options: .regularExpression) != nil else { return nil }
    let root = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
    guard root >= 0 else { return nil }
    defer { close(root) }
    let directories = themesRoot.path.split(separator: "/").map(String.init) + [themeID]
    guard let directory = openDirectory(directories, relativeTo: root) else { return nil }
    defer { close(directory) }
    let config = openat(directory, "theme.json", O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    guard config >= 0 else { return nil }
    defer { close(config) }
    guard let configIdentity = identity(config, limit: 1024 * 1024) else { return nil }
    let imagePath: String
    if let cached = configurations[themeID], cached.identity == configIdentity {
      imagePath = cached.image
    } else {
      guard let data = boundedRead(config, limit: 1024 * 1024, identity: configIdentity),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let path = object["image"] as? String,
            validComponents(path) != nil else { return nil }
      imagePath = path
      if configurations.count >= 128 { configurations.removeAll() }
      configurations[themeID] = (configIdentity, path)
    }
    guard var components = validComponents(imagePath), let filename = components.popLast(),
          let imageDirectory = openDirectory(components, relativeTo: directory) else { return nil }
    defer { close(imageDirectory) }
    let imageFile = openat(imageDirectory, filename, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    guard imageFile >= 0 else { return nil }
    defer { close(imageFile) }
    guard let imageIdentity = identity(imageFile, limit: Self.maximumImageBytes) else { return nil }
    let key = "\(themeID)|\(configIdentity)|\(imagePath)|\(imageIdentity)" as NSString
    if let cached = images.object(forKey: key) { return cached.artwork }
    guard let data = boundedRead(imageFile, limit: Self.maximumImageBytes, identity: imageIdentity) else { return nil }
    let artwork = thumbnail(data, imagePath: imagePath)
    let cost = artwork.map { $0.image.bytesPerRow * $0.image.height } ?? 1
    images.setObject(CachedArtwork(artwork), forKey: key, cost: cost)
    return artwork
  }

  private func thumbnail(_ data: Data, imagePath: String) -> ThemeArtwork? {
    guard supportedMagic(data),
          let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int,
          let height = properties[kCGImagePropertyPixelHeight] as? Int,
          width > 0, height > 0, width <= 16384, height <= 16384,
          width * height <= 50_000_000,
          let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.thumbnailPixelSize
          ] as CFDictionary),
          thumbnail.width <= Self.thumbnailPixelSize, thumbnail.height <= Self.thumbnailPixelSize else { return nil }
    return ThemeArtwork(image: thumbnail, filename: imagePath, pixelWidth: width, pixelHeight: height)
  }

  private func validComponents(_ path: String) -> [String]? {
    guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"), !path.contains("\0") else { return nil }
    let components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    guard components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
    return components
  }

  private func openDirectory(_ components: [String], relativeTo descriptor: Int32) -> Int32? {
    var current = dup(descriptor)
    guard current >= 0 else { return nil }
    for component in components {
      guard !component.isEmpty, component != ".", component != "..", !component.contains("\0") else {
        close(current)
        return nil
      }
      let next = openat(current, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
      close(current)
      guard next >= 0 else { return nil }
      current = next
    }
    return current
  }

  private func identity(_ descriptor: Int32, limit: Int) -> String? {
    var metadata = stat()
    guard fstat(descriptor, &metadata) == 0,
          metadata.st_mode & S_IFMT == S_IFREG, metadata.st_nlink == 1,
          metadata.st_size > 0, metadata.st_size <= limit else { return nil }
    return "\(metadata.st_dev):\(metadata.st_ino):\(metadata.st_size):\(metadata.st_mtimespec.tv_sec):\(metadata.st_mtimespec.tv_nsec):\(metadata.st_ctimespec.tv_sec):\(metadata.st_ctimespec.tv_nsec)"
  }

  private func boundedRead(_ descriptor: Int32, limit: Int, identity expected: String) -> Data? {
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    while data.count <= limit {
      let count = read(descriptor, &buffer, min(buffer.count, limit + 1 - data.count))
      if count < 0 {
        if errno == EINTR { continue }
        return nil
      }
      if count == 0 {
        return identity(descriptor, limit: limit) == expected ? data : nil
      }
      data.append(contentsOf: buffer.prefix(count))
    }
    return nil
  }

  private func supportedMagic(_ data: Data) -> Bool {
    let bytes = Array(data.prefix(12))
    return bytes.starts(with: [137, 80, 78, 71, 13, 10, 26, 10])
      || bytes.starts(with: [255, 216, 255])
      || (bytes.count == 12 && Array(bytes[0..<4]) == Array("RIFF".utf8)
        && Array(bytes[8..<12]) == Array("WEBP".utf8))
  }
}
