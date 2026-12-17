import DeviceActivity
import ManagedSettings

final class FocusMonitor: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        // A delayed callback for an earlier timer must never remove a newer shield.
        ManagedSettingsStore(named: .init(activity.rawValue)).clearAllSettings()
    }
}
