import DeviceActivity
import ExtensionKit
import SwiftUI

@main struct UsageReport: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        UsageScene { duration in
            Text(duration).font(.title2.monospacedDigit())
        }
    }
}

struct UsageScene: DeviceActivityReportScene {
    let context = DeviceActivityReport.Context("Atempo.today")
    let content: (String) -> Text

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> String {
        var seconds = 0.0
        for await device in data {
            for await segment in device.activitySegments { seconds += segment.totalActivityDuration }
        }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}
