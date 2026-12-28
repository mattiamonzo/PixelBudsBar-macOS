import Foundation
import MaestroIOBluetooth

@MainActor
extension BudsViewModel {
    enum ConnectionState: Equatable {
        case idle
        case connecting
        case connected
        /// macOS has no link to the buds (asleep in the case, or in use on
        /// another device). We wait for macOS to connect them rather than
        /// paging them ourselves.
        case notConnected
        case error(String)
    }

    struct BudsSnapshot: Equatable {
        var updatedAt: Date
        var leftBattery: Int32
        var leftCharging: Bool
        var rightBattery: Int32
        var rightCharging: Bool
        var caseBattery: Int32
        var caseChargingKnown: Bool
        var caseCharging: Bool
        var leftInCase: Bool
        var rightInCase: Bool
        var anc: MaestroPw_AncState
        var deviceName: String
        var supportsAdaptiveAnc: Bool
        /// Optional bools: `nil` means we never managed to read the current
        /// value (read may fail on certain firmwares with server status 2).
        /// Writes still work; the UI shows the toggle as indeterminate.
        var conversationDetection: Bool?
        var multipoint: Bool?
        var touchControls: Bool?
        /// Long-press action per ear (ANC control vs Assistant) and which ANC
        /// modes the long-press cycles through. Both `nil` until the initial
        /// read completes.
        var gestureControl: MaestroPw_GestureControl?
        var ancGestureLoop: MaestroPw_AncrGestureLoop?
        /// Pause-when-removed feature. `nil` until read.
        var onHeadDetection: Bool?
        /// "Volume EQ": firmware auto-tweaks the response curve based on level.
        var volumeEqEnabled: Bool?
        /// 5-band parametric EQ (-6…+6 dB per band). `nil` until read.
        var eq: MaestroPw_EqBands?
        /// The named preset that matches the current EQ bands, or `nil` when
        /// the user has a custom (non-matching) configuration or EQ hasn't
        /// loaded yet. Recomputed whenever `eq` changes.
        var eqPreset: EqPreset? { eq.flatMap { EqPreset.match($0) } }
        /// L/R volume balance in the wire format: 0…200 where parity encodes
        /// which side is louder (even = left bias, odd = right bias).
        var volumeAsymmetry: Int32?
        /// Sums both channels to mono so a single bud carries the full mix.
        var monoAudio: Bool?
        /// Warns after prolonged loud listening (hearing health).
        /// `nil` until the initial read completes (may fail on older firmware).
        var volumeExposureNotifications: Bool?
        /// Increases touch-sensor sensitivity — useful when wearing gloves.
        /// Proto field is Int32; we surface it as Bool (0 = off, non-zero = on).
        /// `nil` until the initial read completes.
        var ottsMode: Bool?
        /// Read-once metadata about the device: firmware versions + serial
        /// numbers per bud and the case. `nil` until the initial reads succeed
        /// (these don't change during a session so we never re-fetch).
        var deviceInfo: DeviceInfo?
        /// Active A2DP codec label derived from CoreAudio stream format.
        /// `nil` while the probe hasn't completed or the codec can't be determined
        /// (hide the label rather than showing "Unknown"). Updated once per session
        /// shortly after the connection is established.
        var activeCodec: String?
        /// True when the buds report audio is currently playing from another
        /// connected host (multipoint quiet mode).
        var isQuietMode: Bool = false

        /// Whether each bud is physically in the user's ear, as synthesised from
        /// proximity-sensor edge events streamed by `SubscribeToOobeActions`.
        /// Starts `.unknown` (no event yet received) or `.outOfEar` (if the bud
        /// is in the case at connect time). Transitions to `.inEar` / `.outOfEar`
        /// on ON_HEAD / OFF_HEAD events respectively.
        /// Reverts to `.outOfEar` whenever placement reports the bud is in the case.
        var leftInEar: InEarState = .unknown
        var rightInEar: InEarState = .unknown

        /// Closing the case lid puts docked buds (and the case) to sleep: they
        /// stop reporting and read back as 0% / unknown. Rather than show 0% or
        /// hide the case, we keep the last level we heard and flag it stale.
        /// Cleared as soon as that source reports again.
        var leftStale = false
        var rightStale = false
        var caseStale = false
        /// When the most recent stale period began (the lid closing).
        var staleSince: Date?
        var anyStale: Bool { leftStale || rightStale || caseStale }

        /// True when both buds are reported sitting in the case. In this state
        /// the firmware rejects practically every settings write (status 9 /
        /// FAILED_PRECONDITION), so the UI surfaces a banner and grays out
        /// the most affected control (ANC picker).
        var bothInCase: Bool { leftInCase && rightInCase }
    }

    /// Physical wearing state of a single earbud, synthesised from OOBE action events.
    /// `unknown` means no event has arrived yet — the bud is out of the case but
    /// we haven't observed the user putting it in or taking it out.
    enum InEarState: Equatable {
        case unknown
        case inEar
        case outOfEar
    }

    struct DeviceInfo: Equatable {
        var firmwareLeft: String
        var firmwareRight: String
        var firmwareCase: String
        var serialLeft: String
        var serialRight: String
        var serialCase: String
    }

    private static let lastCaseBatteryKey = "lastKnownCaseBattery"
    private static let lastCaseTimeKey = "lastKnownCaseTime"
    private static let lastCaseMaxAge: TimeInterval = 4 * 3600

    static func saveCaseBattery(_ percent: Int32) {
        guard percent > 0 else { return }
        UserDefaults.standard.set(Int(percent), forKey: lastCaseBatteryKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCaseTimeKey)
    }

    static var caseReadingIsOld: Bool {
        Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: lastCaseTimeKey) > 15 * 60
    }

    static func cachedCaseBattery() -> Int? {
        let defaults = UserDefaults.standard
        let savedPct = defaults.integer(forKey: lastCaseBatteryKey)
        let savedTime = defaults.double(forKey: lastCaseTimeKey)
        let isFresh = savedTime > 0 && (Date().timeIntervalSince1970 - savedTime) < lastCaseMaxAge
        return (savedPct > 0 && isFresh) ? savedPct : nil
    }
}
