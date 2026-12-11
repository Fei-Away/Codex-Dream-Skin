import Foundation

public struct SemanticVersion: Comparable, Hashable, CustomStringConvertible, Sendable {
  public enum PrereleaseChannel: String, Comparable, Hashable, Sendable {
    case alpha
    case beta
    case rc

    private var rank: Int {
      switch self {
      case .alpha: return 0
      case .beta: return 1
      case .rc: return 2
      }
    }

    public static func < (lhs: PrereleaseChannel, rhs: PrereleaseChannel) -> Bool {
      lhs.rank < rhs.rank
    }
  }

  public struct Prerelease: Comparable, Hashable, CustomStringConvertible, Sendable {
    public let channel: PrereleaseChannel
    public let number: Int

    public init(channel: PrereleaseChannel, number: Int) {
      self.channel = channel
      self.number = number
    }

    public var description: String {
      "\(channel.rawValue).\(number)"
    }

    public static func < (lhs: Prerelease, rhs: Prerelease) -> Bool {
      if lhs.channel != rhs.channel { return lhs.channel < rhs.channel }
      return lhs.number < rhs.number
    }
  }

  public let major: Int
  public let minor: Int
  public let patch: Int
  public let prerelease: Prerelease?

  public var isPrerelease: Bool {
    prerelease != nil
  }

  public init?(_ source: String) {
    var value = source.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.first == "v" || value.first == "V" {
      value.removeFirst()
    }
    let split = value.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
    let coreParts = split[0].split(separator: ".", omittingEmptySubsequences: false)
    let hasPrerelease = split.count == 2
    guard hasPrerelease ? coreParts.count == 3 : (1...3).contains(coreParts.count) else {
      return nil
    }
    var numbers: [Int] = []
    for part in coreParts {
      guard !part.isEmpty,
            part.allSatisfy({ $0.isASCII && $0.isNumber }),
            (!hasPrerelease || part.count == 1 || !part.hasPrefix("0")),
            let number = Int(part),
            number >= 0 else {
        return nil
      }
      numbers.append(number)
    }
    while numbers.count < 3 {
      numbers.append(0)
    }
    if hasPrerelease {
      let preParts = split[1].split(separator: ".", omittingEmptySubsequences: false)
      guard preParts.count == 2,
            let channel = PrereleaseChannel(rawValue: String(preParts[0])) else {
        return nil
      }
      let numPart = preParts[1]
      guard !numPart.isEmpty,
            numPart.allSatisfy({ $0.isASCII && $0.isNumber }),
            (numPart.count == 1 || !numPart.hasPrefix("0")),
            let preNumber = Int(numPart),
            preNumber >= 0 else {
        return nil
      }
      prerelease = Prerelease(channel: channel, number: preNumber)
    } else {
      prerelease = nil
    }
    major = numbers[0]
    minor = numbers[1]
    patch = numbers[2]
  }

  public var description: String {
    if let prerelease {
      return "\(major).\(minor).\(patch)-\(prerelease)"
    }
    return "\(major).\(minor).\(patch)"
  }

  public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
    if lhs.major != rhs.major { return lhs.major < rhs.major }
    if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
    if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
    switch (lhs.prerelease, rhs.prerelease) {
    case (nil, nil):
      return false
    case (.some, nil):
      return true
    case (nil, .some):
      return false
    case (.some(let leftPre), .some(let rightPre)):
      return leftPre < rightPre
    }
  }
}
