import ActivityKit
import Foundation

struct Transfer: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var percent: Int
    }
    var token: UUID
}
