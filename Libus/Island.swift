import ActivityKit
import WebKit

@MainActor
final class Island {
    var activities: [ObjectIdentifier:Activity<Transfer>] = [:]
    var jobs: [ObjectIdentifier:Task<Void,Never>] = [:]
    func start(_ download: WKDownload) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, UserDefaults.standard.object(forKey:"island") as? Bool != false else { return }
        let key = ObjectIdentifier(download)
        let content = ActivityContent(state:Transfer.ContentState(percent:-1),staleDate:Date().addingTimeInterval(90))
        guard let activity = try? Activity.request(attributes:Transfer(token:UUID()),content:content,pushType:nil) else { return }
        activities[key] = activity
        jobs[key] = Task { [weak download] in
            var previous = -1
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds:1_000_000_000)
                guard !Task.isCancelled, let progress = download?.progress else { return }
                let value = progress.totalUnitCount > 0 ? Int(min(1,max(0,progress.fractionCompleted))*100) : -1
                if previous != value {
                    previous = value
                    await activity.update(ActivityContent(state:Transfer.ContentState(percent:value),staleDate:Date().addingTimeInterval(90)))
                }
            }
        }
    }
    func end(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        jobs.removeValue(forKey:key)?.cancel()
        if let activity = activities.removeValue(forKey:key) {
            Task { await activity.end(nil,dismissalPolicy:.immediate) }
        }
    }
}
