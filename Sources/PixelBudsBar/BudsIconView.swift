import SwiftUI
import AppKit

enum BudsAsset {
    nonisolated(unsafe) static let cache = NSCache<NSString, NSImage>()

    static func image(named baseName: String) -> NSImage? {
        if let hit = cache.object(forKey: baseName as NSString) { return hit }
        let img = load(baseName)
        if let img { cache.setObject(img, forKey: baseName as NSString) }
        return img
    }

    private static func load(_ baseName: String) -> NSImage? {
        var candidates: [Bundle] = []

        if let url = Bundle.main.url(forResource: "PixelBudsMacOS_PixelBudsBar", withExtension: "bundle"),
           let b = Bundle(url: url) {
            candidates.append(b)
        }
        candidates.append(Bundle.main)
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif

        for bundle in candidates {
            if let url = bundle.url(forResource: baseName, withExtension: "png"),
               let img = NSImage(contentsOf: url) {
                return img
            }
            if let img = bundle.image(forResource: NSImage.Name(baseName)) {
                return img
            }
        }
        return NSImage(named: NSImage.Name(baseName))
    }
}

struct BudsIconView: View {
    let resourceName: String
    let fallbackSymbol: String
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let nsImage = BudsAsset.image(named: resourceName) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: fallbackSymbol)
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: size, height: size)
    }
}
