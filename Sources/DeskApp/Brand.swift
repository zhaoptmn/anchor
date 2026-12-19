import Foundation

/// User-facing product identity. The executable and on-disk data folder keep
/// the historical `LocalDesk` name so existing databases keep working.
public enum Brand {
    public static let productName = "锚点"
    public static let tagline: String? = nil
}
