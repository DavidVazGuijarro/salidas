import SpriteKit
import CoreGraphics

/// Todo el arte del juego se dibuja por código con CoreGraphics:
/// no hay imágenes en el proyecto salvo el icono de la app.
enum TextureFactory {

    // MARK: Base

    static func render(size: CGSize, scale: CGFloat = 3, _ draw: (CGContext) -> Void) -> CGImage? {
        let w = max(1, Int(size.width * scale))
        let h = max(1, Int(size.height * scale))
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        draw(ctx)
        return ctx.makeImage()
    }

    private static func fill(_ ctx: CGContext, _ rect: CGRect, _ radius: CGFloat, _ color: CGColor) {
        let r = min(radius, min(rect.width, rect.height) / 2)
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.fillPath()
    }

    // MARK: Vehículos (vista cenital, morro hacia arriba)

    static func vehicleImage(size: CGSize, body: RGB, accent: RGB, kind: VehicleKind) -> CGImage? {
        render(size: size) { ctx in
            let W = size.width
            let H = size.height
            let glass = CGColor(red: 0.10, green: 0.15, blue: 0.21, alpha: 1)
            let tire = CGColor(gray: 0.05, alpha: 1)

            // Sombra
            fill(ctx, CGRect(x: W * 0.03, y: 0, width: W * 0.94, height: H * 0.985), W * 0.26,
                 CGColor(gray: 0, alpha: 0.28))

            // Ruedas
            let wheelYs: [CGFloat]
            switch kind {
            case .car: wheelYs = [H * 0.10, H * 0.68]
            case .van: wheelYs = [H * 0.08, H * 0.70]
            case .truck: wheelYs = [H * 0.05, H * 0.17, H * 0.76]
            }
            let ww = W * 0.15
            let wh = W * 0.34
            for y in wheelYs {
                fill(ctx, CGRect(x: 0, y: y, width: ww, height: wh), ww * 0.4, tire)
                fill(ctx, CGRect(x: W - ww, y: y, width: ww, height: wh), ww * 0.4, tire)
            }

            switch kind {
            case .car:
                fill(ctx, CGRect(x: W * 0.07, y: H * 0.015, width: W * 0.86, height: H * 0.97), W * 0.24, body.cg)
                fill(ctx, CGRect(x: W * 0.43, y: H * 0.67, width: W * 0.14, height: H * 0.30), 1, accent.cg)
                fill(ctx, CGRect(x: W * 0.43, y: H * 0.02, width: W * 0.14, height: H * 0.235), 1, accent.cg)
                fill(ctx, CGRect(x: W * 0.15, y: H * 0.30, width: W * 0.70, height: H * 0.30), W * 0.14, body.shade(1.14).cg)
                fill(ctx, CGRect(x: W * 0.17, y: H * 0.575, width: W * 0.66, height: H * 0.10), W * 0.08, glass)
                fill(ctx, CGRect(x: W * 0.19, y: H * 0.235, width: W * 0.62, height: H * 0.07), W * 0.06, glass)

            case .van, .truck:
                let cabFraction: CGFloat = kind == .van ? 0.27 : 0.22
                let cabBottom = H * (1 - cabFraction)
                fill(ctx, CGRect(x: W * 0.07, y: H * 0.01, width: W * 0.86, height: H * 0.98), W * 0.20, body.cg)
                fill(ctx, CGRect(x: W * 0.16, y: cabBottom + H * cabFraction * 0.30,
                                 width: W * 0.68, height: H * cabFraction * 0.36), W * 0.08, glass)
                let box: RGB = kind == .truck ? RGB(0.86, 0.87, 0.89) : body.shade(1.12)
                fill(ctx, CGRect(x: W * 0.10, y: H * 0.025, width: W * 0.80, height: cabBottom - H * 0.035),
                     W * 0.10, box.cg)
                var y = H * 0.07
                while y < cabBottom - H * 0.05 {
                    fill(ctx, CGRect(x: W * 0.12, y: y, width: W * 0.76, height: max(1, H * 0.006)), 1,
                         CGColor(gray: 0, alpha: 0.10))
                    y += H * 0.07
                }
                fill(ctx, CGRect(x: W * 0.10, y: cabBottom * 0.5, width: W * 0.80, height: H * 0.035), 1, accent.cg)
            }

            // Faros y pilotos
            let headlight = CGColor(red: 1, green: 0.95, blue: 0.70, alpha: 1)
            let taillight = CGColor(red: 0.92, green: 0.10, blue: 0.10, alpha: 1)
            fill(ctx, CGRect(x: W * 0.12, y: H * 0.955, width: W * 0.20, height: H * 0.026), 2, headlight)
            fill(ctx, CGRect(x: W * 0.68, y: H * 0.955, width: W * 0.20, height: H * 0.026), 2, headlight)
            fill(ctx, CGRect(x: W * 0.12, y: H * 0.020, width: W * 0.20, height: H * 0.022), 2, taillight)
            fill(ctx, CGRect(x: W * 0.68, y: H * 0.020, width: W * 0.20, height: H * 0.022), 2, taillight)
        }
    }

    // MARK: Decoración y efectos

    static func treeImage(color: RGB) -> CGImage? {
        render(size: CGSize(width: 64, height: 64)) { ctx in
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.22))
            ctx.fillEllipse(in: CGRect(x: 8, y: 2, width: 54, height: 54))
            ctx.setFillColor(color.shade(0.78).cg)
            ctx.fillEllipse(in: CGRect(x: 4, y: 6, width: 54, height: 54))
            ctx.setFillColor(color.cg)
            ctx.fillEllipse(in: CGRect(x: 10, y: 14, width: 38, height: 38))
            ctx.setFillColor(color.shade(1.28).cg)
            ctx.fillEllipse(in: CGRect(x: 18, y: 24, width: 18, height: 18))
        }
    }

    static func chevronImage() -> CGImage? {
        render(size: CGSize(width: 40, height: 28)) { ctx in
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.92))
            ctx.setLineWidth(6)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: 6, y: 5))
            ctx.addLine(to: CGPoint(x: 20, y: 22))
            ctx.addLine(to: CGPoint(x: 34, y: 5))
            ctx.strokePath()
        }
    }

    static func glowImage() -> CGImage? {
        render(size: CGSize(width: 128, height: 128), scale: 1) { ctx in
            let colors = [
                CGColor(red: 1, green: 0.95, blue: 0.75, alpha: 0.85),
                CGColor(red: 1, green: 0.95, blue: 0.75, alpha: 0)
            ] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
            let c = CGPoint(x: 64, y: 64)
            ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: 64, options: [])
        }
    }

    static func fadeImage() -> CGImage? {
        render(size: CGSize(width: 8, height: 256), scale: 1) { ctx in
            let colors = [
                CGColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 0),
                CGColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 0.93)
            ] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 40), end: CGPoint(x: 0, y: 256), options: [])
        }
    }

    static func dropImage() -> CGImage? {
        render(size: CGSize(width: 2, height: 22), scale: 2) { ctx in
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 2, height: 22))
        }
    }

    // MARK: Obstáculos de suelo

    static func potholeImage() -> CGImage? {
        render(size: CGSize(width: 64, height: 48)) { ctx in
            ctx.setFillColor(CGColor(gray: 0.32, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 2, y: 3, width: 60, height: 42))
            ctx.setFillColor(CGColor(gray: 0.10, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 7, y: 8, width: 50, height: 32))
            ctx.setFillColor(CGColor(gray: 0.03, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 12, y: 10, width: 38, height: 22))
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.10))
            ctx.fillEllipse(in: CGRect(x: 16, y: 24, width: 14, height: 5))
        }
    }

    static func crackImage() -> CGImage? {
        render(size: CGSize(width: 96, height: 40)) { ctx in
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            let main = [
                CGPoint(x: 2, y: 22), CGPoint(x: 14, y: 16), CGPoint(x: 24, y: 25), CGPoint(x: 38, y: 14),
                CGPoint(x: 50, y: 24), CGPoint(x: 63, y: 13), CGPoint(x: 76, y: 23), CGPoint(x: 94, y: 16)
            ]
            let branchA = [CGPoint(x: 38, y: 14), CGPoint(x: 34, y: 6), CGPoint(x: 40, y: 2)]
            let branchB = [CGPoint(x: 63, y: 13), CGPoint(x: 68, y: 5), CGPoint(x: 64, y: 1)]
            let branchC = [CGPoint(x: 24, y: 25), CGPoint(x: 28, y: 33), CGPoint(x: 24, y: 38)]
            for (width, color) in [(7.0, CGColor(gray: 0.35, alpha: 0.55)), (3.6, CGColor(gray: 0.02, alpha: 1))] {
                ctx.setLineWidth(CGFloat(width))
                ctx.setStrokeColor(color)
                for line in [main, branchA, branchB, branchC] {
                    ctx.addLines(between: line)
                    ctx.strokePath()
                }
            }
        }
    }

    static func rampImage() -> CGImage? {
        render(size: CGSize(width: 64, height: 80)) { ctx in
            fill(ctx, CGRect(x: 6, y: 2, width: 56, height: 74), 8, CGColor(gray: 0, alpha: 0.3))
            fill(ctx, CGRect(x: 2, y: 6, width: 56, height: 72), 8, CGColor(red: 0.45, green: 0.47, blue: 0.52, alpha: 1))
            fill(ctx, CGRect(x: 8, y: 12, width: 44, height: 56), 5, CGColor(red: 0.60, green: 0.62, blue: 0.68, alpha: 1))

            // Franja de aviso en el borde de salida
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 2, y: 62, width: 56, height: 16))
            ctx.setStrokeColor(CGColor(red: 1.0, green: 0.80, blue: 0.10, alpha: 1))
            ctx.setLineWidth(7)
            var x: CGFloat = -20
            while x < 80 {
                ctx.move(to: CGPoint(x: x, y: 60))
                ctx.addLine(to: CGPoint(x: x + 18, y: 80))
                ctx.strokePath()
                x += 14
            }
            ctx.restoreGState()

            // Flecha hacia delante
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.85))
            ctx.move(to: CGPoint(x: 30, y: 54))
            ctx.addLine(to: CGPoint(x: 42, y: 38))
            ctx.addLine(to: CGPoint(x: 34, y: 38))
            ctx.addLine(to: CGPoint(x: 34, y: 20))
            ctx.addLine(to: CGPoint(x: 26, y: 20))
            ctx.addLine(to: CGPoint(x: 26, y: 38))
            ctx.addLine(to: CGPoint(x: 18, y: 38))
            ctx.closePath()
            ctx.fillPath()
        }
    }

    static func coinImage() -> CGImage? {
        render(size: CGSize(width: 48, height: 48)) { ctx in
            let rim = CGColor(red: 0.85, green: 0.58, blue: 0.08, alpha: 1)
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.25))
            ctx.fillEllipse(in: CGRect(x: 6, y: 2, width: 40, height: 40))
            ctx.setFillColor(rim)
            ctx.fillEllipse(in: CGRect(x: 3, y: 5, width: 40, height: 40))
            ctx.setFillColor(CGColor(red: 1.0, green: 0.80, blue: 0.20, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 6, y: 8, width: 34, height: 34))
            ctx.setStrokeColor(rim)
            ctx.setLineWidth(3)
            ctx.strokeEllipse(in: CGRect(x: 12, y: 14, width: 22, height: 22))
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.55))
            ctx.fillEllipse(in: CGRect(x: 11, y: 28, width: 8, height: 8))
        }
    }

    // MARK: Para SwiftUI (garaje)

    private static var previewCache: [String: CGImage] = [:]

    static func preview(for car: CarSpec) -> CGImage? {
        if let cached = previewCache[car.id] { return cached }
        let w: CGFloat = 70
        let size = CGSize(width: w, height: w * car.kind.length)
        let image = vehicleImage(size: size, body: car.body, accent: car.accent, kind: car.kind)
        if let image { previewCache[car.id] = image }
        return image
    }
}
