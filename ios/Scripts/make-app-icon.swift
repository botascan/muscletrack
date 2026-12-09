#!/usr/bin/env swift
// Renders the interim app icon: a sprout growing upward in accentFuel (03 Icon). No arms,
// no bodies. The layered Icon Composer icon described in 03 replaces this later.
//
// Usage (macOS):  swift ios/Scripts/make-app-icon.swift [output-folder]
// Default output: ios/App/Resources/Assets.xcassets/AppIcon.appiconset
// Writes AppIcon.png (light, opaque), AppIcon-Dark.png and AppIcon-Tinted.png (transparent
// backgrounds; the system draws the background for those appearances), each 1024 x 1024.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024

struct RGB {
  let r: CGFloat
  let g: CGFloat
  let b: CGFloat

  init(_ hex: UInt32) {
    r = CGFloat((hex >> 16) & 0xFF) / 255
    g = CGFloat((hex >> 8) & 0xFF) / 255
    b = CGFloat(hex & 0xFF) / 255
  }

  func cgColor(alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
  }
}

struct Variant {
  let fileName: String
  let background: RGB?
  let glyph: RGB
}

let variants = [
  Variant(fileName: "AppIcon.png", background: RGB(0xFF_F3E8), glyph: RGB(0xC2_410C)),
  Variant(fileName: "AppIcon-Dark.png", background: nil, glyph: RGB(0xFF_8A3D)),
  Variant(fileName: "AppIcon-Tinted.png", background: nil, glyph: RGB(0xFF_FFFF)),
]

/// An almond-shaped leaf from `base` to `tip`, `width` wide at its middle.
func leaf(from base: CGPoint, to tip: CGPoint, width: CGFloat) -> CGPath {
  let mid = CGPoint(x: (base.x + tip.x) / 2, y: (base.y + tip.y) / 2)
  let dx = tip.x - base.x
  let dy = tip.y - base.y
  let length = (dx * dx + dy * dy).squareRoot()
  let normal = CGPoint(x: -dy / length * width, y: dx / length * width)
  let path = CGMutablePath()
  path.move(to: base)
  path.addQuadCurve(to: tip, control: CGPoint(x: mid.x + normal.x, y: mid.y + normal.y))
  path.addQuadCurve(to: base, control: CGPoint(x: mid.x - normal.x, y: mid.y - normal.y))
  path.closeSubpath()
  return path
}

func render(_ variant: Variant) -> CGImage? {
  let opaque = variant.background != nil
  let info = opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast
  guard
    let space = CGColorSpace(name: CGColorSpace.sRGB),
    let context = CGContext(
      data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: info.rawValue)
  else { return nil }

  // Draw in top-left coordinates.
  context.translateBy(x: 0, y: CGFloat(size))
  context.scaleBy(x: 1, y: -1)

  if let background = variant.background {
    context.setFillColor(background.cgColor())
    context.fill(CGRect(x: 0, y: 0, width: size, height: size))
  } else {
    context.clear(CGRect(x: 0, y: 0, width: size, height: size))
  }

  let glyph = variant.glyph.cgColor()

  // Ground: a soft capsule the sprout grows from.
  context.setFillColor(variant.glyph.cgColor(alpha: 0.3))
  context.addPath(
    CGPath(
      roundedRect: CGRect(x: 332, y: 812, width: 360, height: 56), cornerWidth: 28,
      cornerHeight: 28, transform: nil))
  context.fillPath()

  // Stem, curving gently upward.
  let stem = CGMutablePath()
  stem.move(to: CGPoint(x: 512, y: 812))
  stem.addCurve(
    to: CGPoint(x: 526, y: 452), control1: CGPoint(x: 500, y: 690),
    control2: CGPoint(x: 540, y: 560))
  context.setStrokeColor(glyph)
  context.setLineWidth(60)
  context.setLineCap(.round)
  context.addPath(stem)
  context.strokePath()

  // Two leaves, the upper one larger: growth.
  context.setFillColor(glyph)
  context.addPath(leaf(from: CGPoint(x: 506, y: 620), to: CGPoint(x: 236, y: 452), width: 92))
  context.fillPath()
  context.addPath(leaf(from: CGPoint(x: 520, y: 476), to: CGPoint(x: 820, y: 236), width: 118))
  context.fillPath()

  return context.makeImage()
}

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let defaultOutput = scriptURL.deletingLastPathComponent()
  .appendingPathComponent("../App/Resources/Assets.xcassets/AppIcon.appiconset")
  .standardizedFileURL
let output =
  CommandLine.arguments.count > 1
  ? URL(fileURLWithPath: CommandLine.arguments[1]) : defaultOutput

var failed = false
for variant in variants {
  let url = output.appendingPathComponent(variant.fileName)
  guard
    let image = render(variant),
    let destination = CGImageDestinationCreateWithURL(
      url as CFURL, UTType.png.identifier as CFString, 1, nil)
  else {
    print("Could not render \(variant.fileName)")
    failed = true
    continue
  }
  CGImageDestinationAddImage(destination, image, nil)
  if CGImageDestinationFinalize(destination) {
    print("Wrote \(url.path)")
  } else {
    print("Could not write \(url.path)")
    failed = true
  }
}
exit(failed ? 1 : 0)
