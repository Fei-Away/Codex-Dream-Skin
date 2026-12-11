import XCTest
import Foundation
import CoreGraphics
import ImageIO
import Darwin
@testable import DreamSkinCore

final class ThemeArtworkLoaderTests: XCTestCase {
  private func fixture(_ body: (URL, ThemeArtworkLoader) throws -> Void) throws {
    let canonical = try XCTUnwrap(realpath(FileManager.default.temporaryDirectory.path, nil))
    defer { free(canonical) }
    let root = URL(fileURLWithPath: String(cString: canonical)).appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root.appendingPathComponent("saved"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try configure(root, image: "background.png")
    try png(width: 1600, height: 900).write(to: root.appendingPathComponent("saved/background.png"))
    try body(root, ThemeArtworkLoader(themesRoot: root))
  }

  private func configure(_ root: URL, image: String) throws {
    try JSONSerialization.data(withJSONObject: ["id": "saved", "name": "Saved", "image": image])
      .write(to: root.appendingPathComponent("saved/theme.json"))
  }

  private func png(width: Int, height: Int) throws -> Data {
    let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let image = try XCTUnwrap(context.makeImage())
    let data = NSMutableData()
    let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    return data as Data
  }

  func testThumbnailIsBoundedCachedAndInvalidatedAfterImageReplacement() throws {
    try fixture { root, loader in
      let first = try XCTUnwrap(loader.artwork(for: "saved"))
      XCTAssertEqual(first.pixelWidth, 1600)
      XCTAssertEqual(first.pixelHeight, 900)
      XCTAssertEqual(first.image.width, ThemeArtworkLoader.thumbnailPixelSize)
      let second = try XCTUnwrap(loader.artwork(for: "saved"))
      XCTAssertTrue(first.image === second.image)
      try png(width: 800, height: 600).write(to: root.appendingPathComponent("saved/background.png"), options: .atomic)
      let changed = try XCTUnwrap(loader.artwork(for: "saved"))
      XCTAssertEqual(changed.pixelWidth, 800)
      XCTAssertEqual(changed.pixelHeight, 600)
      XCTAssertFalse(first.image === changed.image)
    }
  }

  func testTraversalAbsolutePathsEmptyComponentsAndInvalidIDsAreRejected() throws {
    try fixture { root, loader in
      for id in ["", ".", "..", "../saved", "saved/child", "saved\0other"] {
        XCTAssertNil(loader.artwork(for: id), id)
      }
      for image in ["../background.png", "/etc/passwd", "nested/../../background.png", "./background.png",
                    "nested//background.png", "nested\\background.png", "", "background.png\0hidden"] {
        try configure(root, image: image)
        XCTAssertNil(loader.artwork(for: "saved"), image)
      }
    }
  }

  func testDirectoryConfigImageAndIntermediateSymlinksAreRejected() throws {
    try fixture { root, loader in
      let fm = FileManager.default
      try fm.createSymbolicLink(at: root.appendingPathComponent("alias"), withDestinationURL: root.appendingPathComponent("saved"))
      XCTAssertNil(loader.artwork(for: "alias"))
      let config = root.appendingPathComponent("saved/theme.json")
      let realConfig = root.appendingPathComponent("config.json")
      try fm.moveItem(at: config, to: realConfig)
      try fm.createSymbolicLink(at: config, withDestinationURL: realConfig)
      XCTAssertNil(loader.artwork(for: "saved"))
      try fm.removeItem(at: config)
      try fm.moveItem(at: realConfig, to: config)
      let image = root.appendingPathComponent("saved/background.png")
      let external = root.appendingPathComponent("outside.png")
      try fm.moveItem(at: image, to: external)
      try fm.createSymbolicLink(at: image, withDestinationURL: external)
      XCTAssertNil(loader.artwork(for: "saved"))
      try fm.createSymbolicLink(at: root.appendingPathComponent("saved/nested"), withDestinationURL: root)
      try configure(root, image: "nested/outside.png")
      XCTAssertNil(loader.artwork(for: "saved"))
      let aliasRoot = root.appendingPathComponent("root-alias")
      try fm.createSymbolicLink(at: aliasRoot, withDestinationURL: root)
      XCTAssertNil(ThemeArtworkLoader(themesRoot: aliasRoot).artwork(for: "saved"))
    }
  }

  func testHardlinksSpecialFilesAndCachedImageReplacedByLinkAreRejected() throws {
    try fixture { root, loader in
      XCTAssertNotNil(loader.artwork(for: "saved"))
      let image = root.appendingPathComponent("saved/background.png")
      let external = root.appendingPathComponent("outside.png")
      try FileManager.default.moveItem(at: image, to: external)
      try FileManager.default.createSymbolicLink(at: image, withDestinationURL: external)
      XCTAssertNil(loader.artwork(for: "saved"))
      try FileManager.default.removeItem(at: image)
      try FileManager.default.linkItem(at: external, to: image)
      XCTAssertNil(loader.artwork(for: "saved"))
      try FileManager.default.removeItem(at: image)
      XCTAssertEqual(mkfifo(image.path, 0o600), 0)
      XCTAssertNil(loader.artwork(for: "saved"))
    }
  }

  func testEmptyOversizeCorruptAndOversizeDimensionImagesAreRejected() throws {
    try fixture { root, loader in
      let image = root.appendingPathComponent("saved/background.png")
      for data in [Data(), Data("not an image".utf8), Data([137, 80, 78, 71, 13, 10, 26, 10]),
                   Data(repeating: 0, count: ThemeArtworkLoader.maximumImageBytes + 1),
                   try png(width: 16385, height: 1)] {
        try data.write(to: image, options: .atomic)
        XCTAssertNil(loader.artwork(for: "saved"))
      }
      try png(width: 32, height: 32).write(to: image, options: .atomic)
      for data in [Data(), Data("{}".utf8), Data("broken".utf8), Data(repeating: 32, count: 1024 * 1024 + 1)] {
        try data.write(to: root.appendingPathComponent("saved/theme.json"), options: .atomic)
        XCTAssertNil(loader.artwork(for: "saved"))
      }
    }
  }

  func testNestedRegularImageAndConfigImageChange() throws {
    try fixture { root, loader in
      XCTAssertNotNil(loader.artwork(for: "saved"))
      try FileManager.default.createDirectory(at: root.appendingPathComponent("saved/art"), withIntermediateDirectories: false)
      try png(width: 400, height: 200).write(to: root.appendingPathComponent("saved/art/new.png"))
      try configure(root, image: "art/new.png")
      let artwork = try XCTUnwrap(loader.artwork(for: "saved"))
      XCTAssertEqual(artwork.filename, "art/new.png")
      XCTAssertEqual(artwork.pixelWidth, 400)
    }
  }

  func testByteLimitBoundariesPermitValidFiles() throws {
    try fixture { root, loader in
      let image = root.appendingPathComponent("saved/background.png")
      var data = try png(width: 32, height: 32)
      data.append(Data(repeating: 0, count: ThemeArtworkLoader.maximumImageBytes - data.count))
      try data.write(to: image, options: .atomic)
      XCTAssertNotNil(loader.artwork(for: "saved"))
      data.append(0)
      try data.write(to: image, options: .atomic)
      XCTAssertNil(loader.artwork(for: "saved"))
      try png(width: 32, height: 32).write(to: image, options: .atomic)
      let config = root.appendingPathComponent("saved/theme.json")
      var json = try Data(contentsOf: config)
      json.append(Data(repeating: 32, count: 1024 * 1024 - json.count))
      try json.write(to: config, options: .atomic)
      XCTAssertNotNil(loader.artwork(for: "saved"))
    }
  }

  func testImagePixelAreaLimitIsCheckedBeforeDecoding() throws {
    try fixture { root, loader in
      let data = try png(width: 10000, height: 5001)
      let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
      let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
      XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 10000)
      XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, 5001)
      try data.write(to: root.appendingPathComponent("saved/background.png"), options: .atomic)
      XCTAssertNil(loader.artwork(for: "saved"))
    }
  }
}
