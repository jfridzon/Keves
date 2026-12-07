// Draws the Keves app icon: four grid cells, three full and one partly done.
// The cells use the same continuous corner curve as the iOS icon shape, so every
// corner in the icon is drawn with one curve family.
//
//   swift tools/make-icon.swift
//
// Writes the light, dark and tinted 1024 px icons into the asset catalog,
// and a 512 px preview for the README.

import AppKit
import SwiftUI

let size: CGFloat = 1024
let cell: CGFloat = 330        // 2 cells + gap = 704, about 69% of the icon
let gap: CGFloat = 44
let radius = cell * 0.2237     // iOS icon corner ratio, applied to each cell
let partial = 0.36             // the fourth cell: not done yet

enum Variant { case light, dark, tinted }

struct Icon: View {
    let variant: Variant

    var body: some View {
        ZStack {
            background
            VStack(spacing: gap) {
                HStack(spacing: gap) { square(1); square(1) }
                HStack(spacing: gap) { square(1); square(partial) }
            }
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder var background: some View {
        switch variant {
        case .light:
            LinearGradient(colors: [Color(red: 0.180, green: 0.255, blue: 0.537),
                                    Color(red: 0.094, green: 0.141, blue: 0.318)],
                           startPoint: .top, endPoint: .bottom)
        case .dark, .tinted:
            Color.clear
        }
    }

    var ink: Color {
        switch variant {
        case .light: Color(red: 0.965, green: 0.941, blue: 0.894)
        case .dark: Color(red: 0.580, green: 0.651, blue: 1.0)
        case .tinted: .white
        }
    }

    func square(_ opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(ink.opacity(opacity))
            .frame(width: cell, height: cell)
    }
}

@MainActor
func write(_ variant: Variant, to path: String, pixels: CGFloat = size, opaque: Bool) {
    let renderer = ImageRenderer(content: Icon(variant: variant))
    renderer.scale = pixels / size
    guard let image = renderer.cgImage else { fatalError("render failed") }
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote", path)
}

let dir = "Keves/Resources/Assets.xcassets/AppIcon.appiconset"
MainActor.assumeIsolated {
    write(.light, to: "\(dir)/icon-light.png", opaque: true)
    write(.dark, to: "\(dir)/icon-dark.png", opaque: false)
    write(.tinted, to: "\(dir)/icon-tinted.png", opaque: false)
    write(.light, to: "docs/icon.png", pixels: 512, opaque: true)
}
