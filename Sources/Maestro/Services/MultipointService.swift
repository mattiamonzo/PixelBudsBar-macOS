import Foundation
import SwiftProtobuf

/// Wrapper around the `maestro_pw.Multipoint` RPC service.
/// Lets the app detect whether audio is currently playing from another host
/// (quiet mode) and request switching audio focus back to this Mac.
public struct MultipointService: Sendable {
    private static let servicePath = "maestro_pw.Multipoint"

    public let connection: RpcConnection
    public let channel: UInt32

    public init(connection: RpcConnection, channel: UInt32) {
        self.connection = connection
        self.channel = channel
    }

    /// Streams quiet mode changes.
    /// `true` means the buds are currently playing audio from another connected host.
    public func subscribeToQuietModeStatus() async throws -> AsyncThrowingStream<Bool, Error> {
        let raw = try await connection.serverStream(
            channel: channel,
            path: RpcPath(service: Self.servicePath, method: "SubscribeToQuietModeStatus"),
            request: Google_Protobuf_Empty()
        )
        return AsyncThrowingStream<Bool, Error> { continuation in
            let task = Task {
                do {
                    for try await bytes in raw {
                        let event = try MaestroPw_QuietModeStatusEvent(serializedBytes: bytes)
                        continuation.yield(event.quiet)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Controls whether the buds are allowed to switch to another connected host.
    /// Passing `false` switches audio focus to this Mac.
    /// Always sends this host's own peer address (10 for Maestro A, 13 for Maestro B).
    public func setSwitchingAllowed(_ allowed: Bool) async throws {
        guard let hostPeer = MaestroChannel.address(for: channel)?.source,
              hostPeer == .maestroA || hostPeer == .maestroB else {
            throw RpcError.channelResolutionFailed
        }

        var msg = MaestroPw_ForceMultipointSwitchMsg()
        msg.host = Int32(hostPeer.rawValue)
        msg.allowSwitching = allowed

        _ = try await connection.unary(
            channel: channel,
            path: RpcPath(service: Self.servicePath, method: "ForceMultipointSwitch"),
            request: msg
        )
    }
}
