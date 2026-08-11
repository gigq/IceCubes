import Foundation

public enum AppInfo {
  public static let appStoreAppId = "6444915884"
  public static let clientName = "IceCubesApp"
  public static let scheme = "icecubesapp://"
  public static let blueskyCallbackScheme = "io.github.gigq"
  public static let scopes = "read write follow push"
  public static let weblink = "https://github.com/gigq/IceCubes"
  public static let revenueCatKey = "appl_JXmiRckOzXXTsHKitQiicXCvMQi"
  public static let defaultServer = "mastodon.social"
  public static var keychainGroup: String {
    Bundle.main.object(forInfoDictionaryKey: "IceCubesKeychainGroup") as? String
      ?? "346J38YKE3.com.thomasricouard.IceCubesApp"
  }
}
