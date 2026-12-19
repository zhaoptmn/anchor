import Foundation

public enum ReviewDetailTarget: Equatable, Sendable {
    case all
    case metric(ReviewMetric)
    case time
}
