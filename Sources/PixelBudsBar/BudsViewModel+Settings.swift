import Foundation
import OSLog
import MaestroIOBluetooth

@MainActor
extension BudsViewModel {
    func setAnc(_ state: MaestroPw_AncState) {
        // Shared write path, so ANC also gets the other-bud fallback.
        writeSetting(
            label: "Noise Control",
            write: { try await $0.setAncState(state) },
            update: { $0.anc = state }
        )
    }

    /// Dismiss the current write-error banner. Called from the UI's close button.
    func clearWriteError() {
        lastWriteError = nil
    }

    /// Translates RPC errors that have predictable user-facing causes into
    /// short actionable hints. Falls back to the raw error string for anything
    /// we don't know how to phrase. The two cases worth special-casing:
    /// Returns a short, user-facing message for write/connection failures.
    /// Connection errors prompt a Bluetooth toggle; setting write failures
    /// intentionally return a concise generic retry hint.
    static func friendlyWriteError(label: String, error: Error) -> String {
        if label == "connection" {
            return String(localized: "Bluetooth connection issue. Turn Bluetooth off and on, then try again.")
        }
        return String(localized: "Couldn't update this setting on the buds. Try again in a moment.")
    }

    func setConversationDetection(_ enabled: Bool) {
        writeSetting(label: "conversation detection",
                     write: { try await $0.setSpeechDetection(enabled) },
                     update: { $0.conversationDetection = enabled })
    }

    func setMultipoint(_ enabled: Bool) {
        writeSetting(label: "multipoint",
                     write: { try await $0.setMultipointEnabled(enabled) },
                     update: { $0.multipoint = enabled })
    }

    func setTouchControls(_ enabled: Bool) {
        writeSetting(label: "touch controls",
                     write: { try await $0.setGestureEnabled(enabled) },
                     update: { $0.touchControls = enabled })
    }

    /// Full GestureControl (both ears) must be written together — there's no
    /// per-ear write. The SettingsView mutates the snapshot's copy and hands
    /// us the new value.
    func setGestureControl(_ control: MaestroPw_GestureControl) {
        writeSetting(label: "hold gesture",
                     write: { try await $0.setGestureControl(control) },
                     update: { $0.gestureControl = control })
    }

    func setAncGestureLoop(_ loop: MaestroPw_AncrGestureLoop) {
        writeSetting(label: "ANC cycle modes",
                     write: { try await $0.setAncrGestureLoop(loop) },
                     update: { $0.ancGestureLoop = loop })
    }

    func setOnHeadDetection(_ enabled: Bool) {
        writeSetting(label: "on-head detection",
                     write: { try await $0.setOnHeadDetection(enabled) },
                     update: { $0.onHeadDetection = enabled })
    }

    func setVolumeEqEnabled(_ enabled: Bool) {
        writeSetting(label: "volume-adaptive EQ",
                     write: { try await $0.setVolumeEqEnabled(enabled) },
                     update: { $0.volumeEqEnabled = enabled })
    }

    func setEq(_ bands: MaestroPw_EqBands) {
        writeSetting(label: "equalizer",
                     write: { try await $0.setCurrentUserEq(bands) },
                     update: { $0.eq = bands })
    }

    /// Convenience wrapper that applies all five bands of a named preset at once.
    /// Delegates entirely to `setEq` so optimistic UI patch and firmware echo
    /// rollback reuse the same code path.
    func setEqPreset(_ preset: EqPreset) {
        setEq(preset.bands)
    }

    /// `raw` is the wire-format value (0…200, even=left bias / odd=right bias).
    /// The SettingsView slider converts a -100…+99 user value to this raw form.
    func setVolumeAsymmetry(_ raw: Int32) {
        writeSetting(label: "balance",
                     write: { try await $0.setVolumeAsymmetry(raw) },
                     update: { $0.volumeAsymmetry = raw })
    }

    func setMonoAudio(_ enabled: Bool) {
        writeSetting(label: "mono audio",
                     write: { try await $0.setSumToMono(enabled) },
                     update: { $0.monoAudio = enabled })
    }

    func setVolumeExposureNotifications(_ enabled: Bool) {
        writeSetting(label: "volume exposure notifications",
                     write: { try await $0.setVolumeExposureNotifications(enabled) },
                     update: { $0.volumeExposureNotifications = enabled })
    }

    // NOTE: setOttsMode is intentionally absent. Writing ALLEGRO_OTTS_MODE
    // causes the buds to drop the RFCOMM connection instead of returning a
    // proper error. The read works fine so we keep ottsMode in the snapshot
    // for future use, but the toggle is hidden from the UI until we understand
    // the correct write semantics.

    /// Common path: write a single setting and patch the snapshot.
    /// `write` performs the RPC; `update` applies the optimistic UI change.
    /// Transport-level failures (RFCOMM writeSync timeout / channel dead) are
    /// routed through `handleWriteError` which also forces a reconnect.
    private func writeSetting(
        label: String,
        write: @escaping (MaestroService) async throws -> Void,
        update: @escaping (inout BudsSnapshot) -> Void
    ) {
        guard connection != nil else { return }
        let skipRetry = snapshot?.bothInCase ?? false
        Task { [weak self] in
            do {
                do {
                    try await Self.writeWithTransientRetry(label: label, skipRetry: skipRetry) {
                        guard let currentService = self?.connection?.service else { return }
                        try await write(currentService)
                    }
                } catch {
                    guard let conn = self?.connection,
                          let altChannel = MaestroChannel.alternativeBudChannel(for: conn.service.channel) else {
                        throw error
                    }
                    
                    budsLog.info("Write failed on channel \(conn.service.channel) with error: \(error, privacy: .public). Trying alternative bud channel \(altChannel)…")
                    
                    let altService = MaestroService(connection: conn.connection, channel: altChannel)
                    
                    // Warm up the cold alternative channel with a quick, harmless query before writing
                    _ = try? await altService.getSoftwareInfo()
                    
                    try await Self.writeWithTransientRetry(label: label, skipRetry: skipRetry) {
                        try await write(altService)
                    }
                    
                    await MainActor.run {
                        self?.connection?.updateService(channel: altChannel)
                        budsLog.info("Successfully switched active channel to \(altChannel)")
                    }
                }
                
                await MainActor.run {
                    guard var s = self?.snapshot else { return }
                    update(&s)
                    s.updatedAt = Date()
                    self?.snapshot = s
                    self?.lastWriteError = nil
                    self?.consecutiveTransportErrors = 0
                }
            } catch {
                await MainActor.run {
                    self?.handleWriteError(error, label: label)
                }
            }
        }
    }

    /// Some `FAILED_PRECONDITION` (9) and `UNAVAILABLE` (14) replies from the
    /// firmware are transient — the buds emit them when they aren't quite
    /// ready to apply a setting (notably, the very first user click after a
    /// session warms up tends to get rejected even with the buds worn). One
    /// brief retry catches those without bothering the user. We skip the
    /// retry when both buds are docked, because then status 9 is the
    /// firmware's correct, persistent answer and another attempt would just
    /// delay the inevitable error.
    private static func writeWithTransientRetry(
        label: String,
        skipRetry: Bool,
        write: @escaping () async throws -> Void
    ) async throws {
        do {
            try await write()
        } catch {
            guard !skipRetry, Self.isTransientServerError(error) else { throw error }
            budsLog.info("transient '\(label, privacy: .public)' rejection — retrying once: \(error, privacy: .public)")
            try? await Task.sleep(nanoseconds: 400_000_000)
            try await write()
        }
    }

    private static func isTransientServerError(_ error: Error) -> Bool {
        guard let rpc = error as? RpcError,
              case .serverError(let status) = rpc else { return false }
        return status == 9 || status == 14
    }

    /// Routes a write error.
    ///
    /// Transport-level failures (writeSync IOReturn errors, `.transportClosed`)
    /// USED to immediately force a reconnect on the theory that a failed write
    /// meant the link was dead. In practice the buds also reject writes during
    /// brief state transitions — putting a bud in the case while a setting
    /// click is in flight, for example — and the firmware then refuses our
    /// reconnect attempts for an extended window, leaving the app stuck in an
    /// infinite "Reconnecting…" loop until the user quits and relaunches.
    ///
    /// New behaviour: surface a "try again" banner and keep the session alive.
    /// Only force a reconnect once we've seen several transport errors in a
    /// row with nothing successful in between, which is the actual signature
    /// of a dead link. The natural inbound-stream death in `runOneSession`
    /// still handles the case where the RFCOMM channel really has closed.
    ///
    /// Server-level RPC rejections (status 9, 12, …) leave the connection
    /// intact; those are per-write policy errors, not link failures, and they
    /// also reset the transport-error counter because a server reply proves
    /// the link is round-tripping.
    private func handleWriteError(_ error: Error, label: String) {
        if Self.isTransportError(error) {
            consecutiveTransportErrors += 1
            budsLog.error("write '\(label, privacy: .public)' transport error #\(self.consecutiveTransportErrors): \(error, privacy: .public)")
            if consecutiveTransportErrors >= Self.forceReconnectAfterTransportErrors {
                budsLog.error("persistent transport errors — forcing reconnect")
                lastWriteError = String(localized: "Bluetooth connection issue. Turn Bluetooth off and on, then try again.")
                clearWriteErrorOnReconnect = true
                connectionState = .connecting
                consecutiveTransportErrors = 0
                let conn = connection
                Task { await conn?.close() }
                return
            }
            lastWriteError = String(localized: "Couldn't update this setting on the buds. Try again in a moment.")
            return
        }
        // Server reply received → link is fine, reset the transport counter.
        consecutiveTransportErrors = 0
        budsLog.error("write '\(label, privacy: .public)' server error: \(error, privacy: .public)")
        lastWriteError = Self.friendlyWriteError(label: label, error: error)
    }

    /// Returns true for errors that indicate the underlying RFCOMM link is
    /// broken: raw transport write failures from IOBluetooth and the RPC-layer
    /// `.transportClosed` that fires when the inbound stream ends.
    private static func isTransportError(_ error: Error) -> Bool {
        if let rpc = error as? RpcError {
            switch rpc {
            case .transportClosed, .timeout: return true
            default: break
            }
        }
        return (error as NSError).domain == "RFCOMMTransport"
    }

}
