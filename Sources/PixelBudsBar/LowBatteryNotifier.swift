import Foundation
@preconcurrency import UserNotifications

@MainActor
final class LowBatteryNotifier {
    static let enabledKey = "pixelBudsBar.lowBatteryNotificationsEnabled"
    static let thresholdKey = "pixelBudsBar.lowBatteryThreshold"
    static let thresholdOptions = [10, 15, 20, 30]

    var threshold: Int {
        get {
            let v = UserDefaults.standard.integer(forKey: Self.thresholdKey)
            return Self.thresholdOptions.contains(v) ? v : 15
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.thresholdKey)
        }
    }

    var isEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: Self.enabledKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: Self.enabledKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.enabledKey)
        }
    }

    private enum SourceKey: String {
        case left
        case right
        case `case`
    }

    private var lowThreshold: Int { threshold }
    private var rearmThreshold: Int { threshold + 5 }

    private var leftArmed = true
    private var rightArmed = true
    private var caseArmed = true

    func process(snapshot: BudsViewModel.BudsSnapshot, isLive: Bool = true) {
        guard isEnabled else { return }
        guard isLive else { return }

        if !snapshot.leftCharging {
            step(
                source: .left,
                level: Int(snapshot.leftBattery),
                armed: &leftArmed,
                label: String(localized: "Left bud")
            )
        }
        if !snapshot.rightCharging {
            step(
                source: .right,
                level: Int(snapshot.rightBattery),
                armed: &rightArmed,
                label: String(localized: "Right bud")
            )
        }
        if snapshot.caseChargingKnown && !snapshot.caseCharging {
            step(
                source: .case,
                level: Int(snapshot.caseBattery),
                armed: &caseArmed,
                label: String(localized: "Case")
            )
        }
    }

    private func step(
        source: SourceKey,
        level: Int,
        armed: inout Bool,
        label: String,
        low: Int? = nil,
        rearm: Int? = nil
    ) {
        let l = low ?? lowThreshold
        let r = rearm ?? rearmThreshold
        if armed && level > 0 && level <= l {
            armed = false
            postNotification(source: source, label: label, level: level)
            return
        }
        if !armed && level >= r {
            armed = true
        }
    }

    private func postNotification(source: SourceKey, label: String, level: Int) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }

            let deliver = {
                let content = UNMutableNotificationContent()
                content.title = "PixelBudsBar"
                switch source {
                case .left:
                    content.body = String(format: String(localized: "Charge your earbuds: left earbud at %d%%.", comment: "Low battery notification body - left"), level)
                case .right:
                    content.body = String(format: String(localized: "Charge your earbuds: right earbud at %d%%.", comment: "Low battery notification body - right"), level)
                case .case:
                    content.body = String(format: String(localized: "Charge your case: case at %d%%.", comment: "Low battery notification body - case"), level)
                }
                content.sound = .default
                content.threadIdentifier = "pixelBudsBar.lowBattery"

                let request = UNNotificationRequest(
                    identifier: "pixelBudsBar.lowBattery.\(source.rawValue)",
                    content: content,
                    trigger: nil
                )
                UNUserNotificationCenter.current().add(request) { error in
                    if let error {
                        Task { @MainActor in
                            self.rearm(source: source)
                        }
                        #if DEBUG
                        print("LowBatteryNotifier add error: \(error)")
                        #endif
                    }
                }
            }

            switch settings.authorizationStatus {
            case .authorized, .provisional:
                deliver()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, error in
                    if granted && error == nil {
                        deliver()
                    } else {
                        Task { @MainActor in
                            self.rearm(source: source)
                        }
                    }
                }
            case .denied, .ephemeral:
                break
            @unknown default:
                break
            }
        }
    }

    private func rearm(source: SourceKey) {
        switch source {
        case .left: leftArmed = true
        case .right: rightArmed = true
        case .case: caseArmed = true
        }
    }
}
