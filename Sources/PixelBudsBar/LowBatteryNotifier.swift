import Foundation
@preconcurrency import UserNotifications

@MainActor
final class LowBatteryNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let enabledKey = "pixelBudsBar.lowBatteryNotificationsEnabled"
    static let thresholdKey = "pixelBudsBar.lowBatteryThreshold"
    static let thresholdOptions = [10, 15, 20, 30]

    nonisolated private static let categoryID = "pixelBudsBar.lowBattery.category"
    nonisolated private static let snoozeActionID = "pixelBudsBar.lowBattery.snooze1h"
    nonisolated private static let snoozeInterval: TimeInterval = 60 * 60     // 1 ora via azione notifica
    private static let debounceInterval: TimeInterval = 1.5       // raggruppa pacchetti ravvicinati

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

    private enum Group: String {
        case earbuds
        case `case`
    }

    private struct LowLevels {
        var left: Int?
        var right: Int?
        var caseLevel: Int?

        var hasEarbuds: Bool { left != nil || right != nil }
        var hasCase: Bool { caseLevel != nil }
        var isEmpty: Bool { !hasEarbuds && !hasCase }
    }

    private var lowThreshold: Int { threshold }
    private var rearmThreshold: Int { threshold + 5 }

    private var lastNotifiedAt: [Group: Date] = [:]
    private var snoozedUntil: [Group: Date] = [:]

    private var pendingLevels = LowLevels()
    private var debounceWorkItem: DispatchWorkItem?

    override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let snoozeAction = UNNotificationAction(
            identifier: Self.snoozeActionID,
            title: String(localized: "Snooze 1h", comment: "Low battery notification snooze action"),
            options: []
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [snoozeAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func process(snapshot: BudsViewModel.BudsSnapshot, isLive: Bool = true) {
        guard isEnabled, isLive else { return }

        let now = Date()
        let low = lowThreshold
        let rearm = rearmThreshold

        // --- Reset cooldown/snooze quando il gruppo torna sopra rearmThreshold ---
        let leftOK = snapshot.leftCharging || Int(snapshot.leftBattery) >= rearm
        let rightOK = snapshot.rightCharging || Int(snapshot.rightBattery) >= rearm
        if leftOK && rightOK && (snapshot.leftBattery > 0 || snapshot.rightBattery > 0) {
            lastNotifiedAt.removeValue(forKey: .earbuds)
            snoozedUntil.removeValue(forKey: .earbuds)
        }

        if snapshot.caseChargingKnown && (snapshot.caseCharging || Int(snapshot.caseBattery) >= rearm) {
            lastNotifiedAt.removeValue(forKey: .case)
            snoozedUntil.removeValue(forKey: .case)
        }

        // --- Rileva sorgenti scariche e idonee alla notifica ---
        var changed = false

        if canNotify(group: .earbuds, now: now) {
            if !snapshot.leftCharging && snapshot.leftBattery > 0 && Int(snapshot.leftBattery) <= low {
                pendingLevels.left = Int(snapshot.leftBattery)
                changed = true
            }
            if !snapshot.rightCharging && snapshot.rightBattery > 0 && Int(snapshot.rightBattery) <= low {
                pendingLevels.right = Int(snapshot.rightBattery)
                changed = true
            }
        }

        if canNotify(group: .case, now: now) {
            if snapshot.caseChargingKnown && !snapshot.caseCharging && snapshot.caseBattery > 0 && Int(snapshot.caseBattery) <= low {
                pendingLevels.caseLevel = Int(snapshot.caseBattery)
                changed = true
            }
        }

        if changed {
            scheduleFlush()
        }
    }

    private func canNotify(group: Group, now: Date) -> Bool {
        if let until = snoozedUntil[group], now < until {
            return false
        }
        if lastNotifiedAt[group] != nil {
            return false
        }
        return true
    }

    private func scheduleFlush() {
        debounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.flushPending()
            }
        }
        debounceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.debounceInterval, execute: item)
    }

    private func flushPending() {
        guard isEnabled else {
            pendingLevels = LowLevels()
            return
        }

        let now = Date()
        var levels = pendingLevels
        pendingLevels = LowLevels()

        if !canNotify(group: .earbuds, now: now) {
            levels.left = nil
            levels.right = nil
        }
        if !canNotify(group: .case, now: now) {
            levels.caseLevel = nil
        }

        guard !levels.isEmpty else { return }

        var groups: [Group] = []
        if levels.hasEarbuds {
            groups.append(.earbuds)
            lastNotifiedAt[.earbuds] = now
        }
        if levels.hasCase {
            groups.append(.case)
            lastNotifiedAt[.case] = now
        }

        postNotification(levels: levels, groups: groups)
    }

    private func buildBody(for levels: LowLevels) -> String {
        if levels.hasEarbuds && levels.hasCase {
            var parts: [String] = []
            if let l = levels.left { parts.append("L \(l)%") }
            if let r = levels.right { parts.append("R \(r)%") }
            if let c = levels.caseLevel {
                let caseWord = String(localized: "Case")
                parts.append("\(caseWord) \(c)%")
            }
            return String(
                format: String(localized: "Charge your earbuds and case: %@.", comment: "Combined low battery notification body"),
                parts.joined(separator: ", ")
            )
        }

        if levels.hasCase, let c = levels.caseLevel {
            return String(
                format: String(localized: "Charge your case: case at %d%%.", comment: "Low battery notification body - case"),
                c
            )
        }

        if let l = levels.left, let r = levels.right {
            return String(
                format: String(localized: "Charge your earbuds: left at %d%%, right at %d%%.", comment: "Low battery notification body - both earbuds"),
                l, r
            )
        } else if let l = levels.left {
            return String(
                format: String(localized: "Charge your earbuds: left earbud at %d%%.", comment: "Low battery notification body - left"),
                l
            )
        } else if let r = levels.right {
            return String(
                format: String(localized: "Charge your earbuds: right earbud at %d%%.", comment: "Low battery notification body - right"),
                r
            )
        }

        return String(localized: "Low battery notifications")
    }

    private func postNotification(levels: LowLevels, groups: [Group]) {
        let body = buildBody(for: levels)
        let groupRawValues = groups.map(\.rawValue)
        let identifier = "pixelBudsBar.lowBattery." + groupRawValues.joined(separator: "+")

        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }

            let deliver = {
                let content = UNMutableNotificationContent()
                content.title = "PixelBudsBar"
                content.body = body
                content.sound = .default
                content.threadIdentifier = "pixelBudsBar.lowBattery"
                content.categoryIdentifier = Self.categoryID
                content.userInfo = ["groups": groupRawValues]

                let request = UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: nil
                )
                UNUserNotificationCenter.current().add(request) { error in
                    if let error {
                        Task { @MainActor in
                            for g in groups {
                                self.lastNotifiedAt.removeValue(forKey: g)
                            }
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
                            for g in groups {
                                self.lastNotifiedAt.removeValue(forKey: g)
                            }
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

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == Self.snoozeActionID,
           let rawGroups = response.notification.request.content.userInfo["groups"] as? [String] {
            let until = Date().addingTimeInterval(Self.snoozeInterval)
            Task { @MainActor in
                for raw in rawGroups {
                    if let group = Group(rawValue: raw) {
                        self.snoozedUntil[group] = until
                        self.lastNotifiedAt.removeValue(forKey: group)
                    }
                }
            }
        }
        completionHandler()
    }
}
