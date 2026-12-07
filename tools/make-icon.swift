// Draws the Keves app icon from the same geometry the app uses (Shared/UI/KevesMark.swift).
//
//   scripts/make-icon.sh
//
// Writes the light, dark and tinted 1024 px icons into the asset catalog,
// and a 512 px preview for the README.

import AppKit
import SwiftUI

enum Variant { case light, dark, tinted }

struct Icon: View {
    let variant: Variant

    var body: some View {
        ZStack {
            if variant == .light {
                LinearGradient(colors: [Brand.top, Brand.bottom], startPoint: .top, endPoint: .bottom)
            }
            KevesMark(color: ink)
        }
        .frame(width: 1024, height: 1024)
    }

    var ink: Color {
        switch variant {
        case .light, .tinted: .white
        case .dark: Color(red: 0.42, green: 0.86, blue: 0.64)
        }
    }
}

@MainActor
func write(_ variant: Variant, to path: String, pixels: CGFloat = 1024, opaque: Bool) {
    let renderer = ImageRenderer(content: Icon(variant: variant))
    renderer.scale = pixels / 1024
    guard let image = renderer.cgImage else { fatalError("render failed") }
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote", path)
}

@main
struct MakeIcon {
    static func main() {
        let dir = "Keves/Resources/Assets.xcassets/AppIcon.appiconset"
        MainActor.assumeIsolated {
            write(.light, to: "\(dir)/icon-light.png", opaque: true)
            write(.dark, to: "\(dir)/icon-dark.png", opaque: false)
            write(.tinted, to: "\(dir)/icon-tinted.png", opaque: false)
            write(.light, to: "docs/icon.png", pixels: 512, opaque: true)
        }
    }
}
