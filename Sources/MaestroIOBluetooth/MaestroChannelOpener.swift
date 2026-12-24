import Foundation
import IOBluetooth

public enum MaestroChannelOpener {
    public static func findFirstPairedBuds() -> IOBluetoothDevice? {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.first { hasMaestro($0) && $0.isConnected() }
            ?? paired.first { hasMaestro($0) }
            ?? paired.first { hasBudsName($0) }
    }

    public static func isBuds(_ d: IOBluetoothDevice) -> Bool {
        hasMaestro(d) || hasBudsName(d)
    }

    private static func hasMaestro(_ d: IOBluetoothDevice) -> Bool {
        let uuid = maestroUUIDBytes.withUnsafeBufferPointer {
            IOBluetoothSDPUUID(bytes: $0.baseAddress!, length: $0.count)
        }
        return d.getServiceRecord(for: uuid) != nil
    }

    private static func hasBudsName(_ d: IOBluetoothDevice) -> Bool {
        let cod = UInt32(d.classOfDevice)
        let nameOK = (d.name ?? "").lowercased().contains("pixel buds")
        return (cod == 0x240404 || cod == 0x244404) && nameOK
    }
}
