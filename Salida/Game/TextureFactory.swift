import SpriteKit
import CoreGraphics
import CoreText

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


    private static func gradientFill(_ ctx: CGContext, _ rect: CGRect, _ radius: CGFloat,
                                     _ colors: [CGColor], vertical: Bool = false) {
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) else { return }
        let r = min(radius, min(rect.width, rect.height) / 2)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.clip()
        let start = vertical ? CGPoint(x: rect.midX, y: rect.minY) : CGPoint(x: rect.minX, y: rect.midY)
        let end = vertical ? CGPoint(x: rect.midX, y: rect.maxY) : CGPoint(x: rect.maxX, y: rect.midY)
        ctx.drawLinearGradient(g, start: start, end: end, options: [])
        ctx.restoreGState()
    }

    private static func glowSpot(_ ctx: CGContext, center: CGPoint, radius: CGFloat, color: CGColor) {
        let clear = color.copy(alpha: 0) ?? color
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color, clear] as CFArray, locations: [0, 1]) else { return }
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    /// Contorno irregular determinista (bordes de baches, follaje).
    private static func blobPath(center: CGPoint, rx: CGFloat, ry: CGFloat, seed: CGFloat, amp: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let steps = 28
        for i in 0..<steps {
            let a = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let wob = 1 + amp * sin(a * 3 + seed) + amp * 0.55 * sin(a * 5 + seed * 2.1)
            let pt = CGPoint(x: center.x + cos(a) * rx * wob, y: center.y + sin(a) * ry * wob)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    private static func starPath(center: CGPoint, outer: CGFloat, inner: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<10 {
            let r = i % 2 == 0 ? outer : inner
            let a = CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }

    // MARK: Vehículos (vista cenital, morro hacia arriba)

    static func vehicleImage(size: CGSize, body: RGB, accent: RGB, kind: VehicleKind) -> CGImage? {
        render(size: size) { ctx in
            let W = size.width
            let H = size.height
            let glassTop = CGColor(red: 0.26, green: 0.38, blue: 0.50, alpha: 1)
            let glassBot = CGColor(red: 0.04, green: 0.07, blue: 0.11, alpha: 1)
            let tire = CGColor(gray: 0.04, alpha: 1)
            let hub = CGColor(gray: 0.34, alpha: 1)
            let bodyShades = [body.shade(0.74).cg, body.shade(1.18).cg, body.shade(0.74).cg]

            if kind == .bike {
                drawBike(ctx, W, H, body, accent)
                return
            }

            // Sombra
            fill(ctx, CGRect(x: W * 0.02, y: 0, width: W * 0.96, height: H * 0.99), W * 0.26,
                 CGColor(gray: 0, alpha: 0.30))

            // Ruedas
            let wheelYs: [CGFloat]
            switch kind {
            case .car: wheelYs = [H * 0.10, H * 0.68]
            case .van: wheelYs = [H * 0.08, H * 0.70]
            case .truck: wheelYs = [H * 0.05, H * 0.17, H * 0.76]
            case .boss: wheelYs = [H * 0.025, H * 0.085, H * 0.145, H * 0.87]
            case .bike: wheelYs = []
            }
            let ww = W * 0.15
            let wh = W * 0.34
            for y in wheelYs {
                fill(ctx, CGRect(x: 0, y: y, width: ww, height: wh), ww * 0.4, tire)
                fill(ctx, CGRect(x: W - ww, y: y, width: ww, height: wh), ww * 0.4, tire)
                fill(ctx, CGRect(x: 0, y: y + wh * 0.3, width: ww * 0.5, height: wh * 0.4), ww * 0.2, hub)
                fill(ctx, CGRect(x: W - ww * 0.5, y: y + wh * 0.3, width: ww * 0.5, height: wh * 0.4), ww * 0.2, hub)
            }

            switch kind {
            case .car:
                let bodyRect = CGRect(x: W * 0.07, y: H * 0.015, width: W * 0.86, height: H * 0.97)
                gradientFill(ctx, bodyRect, W * 0.24, bodyShades)
                // Franjas capó y maletero
                fill(ctx, CGRect(x: W * 0.44, y: H * 0.68, width: W * 0.12, height: H * 0.29), 1, accent.cg.copy(alpha: 0.92) ?? accent.cg)
                fill(ctx, CGRect(x: W * 0.44, y: H * 0.02, width: W * 0.12, height: H * 0.23), 1, accent.cg.copy(alpha: 0.92) ?? accent.cg)
                // Costuras del capó
                fill(ctx, CGRect(x: W * 0.27, y: H * 0.70, width: max(1, W * 0.012), height: H * 0.24), 1, CGColor(gray: 0, alpha: 0.16))
                fill(ctx, CGRect(x: W * 0.72, y: H * 0.70, width: max(1, W * 0.012), height: H * 0.24), 1, CGColor(gray: 0, alpha: 0.16))
                // Cabina: cristal y techo
                gradientFill(ctx, CGRect(x: W * 0.13, y: H * 0.235, width: W * 0.74, height: H * 0.455), W * 0.17,
                             [glassBot, glassTop], vertical: true)
                gradientFill(ctx, CGRect(x: W * 0.20, y: H * 0.315, width: W * 0.60, height: H * 0.285), W * 0.12,
                             [body.shade(0.92).cg, body.shade(1.24).cg, body.shade(0.92).cg])
                // Reflejo del parabrisas
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.20))
                ctx.setLineWidth(max(1, W * 0.035))
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: W * 0.24, y: H * 0.615))
                ctx.addLine(to: CGPoint(x: W * 0.42, y: H * 0.675))
                ctx.strokePath()
                // Espejos
                fill(ctx, CGRect(x: W * 0.01, y: H * 0.60, width: W * 0.09, height: H * 0.04), W * 0.03, body.shade(0.8).cg)
                fill(ctx, CGRect(x: W * 0.90, y: H * 0.60, width: W * 0.09, height: H * 0.04), W * 0.03, body.shade(0.8).cg)
                // Brillo del contorno
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.20))
                ctx.setLineWidth(1)
                ctx.addPath(CGPath(roundedRect: bodyRect.insetBy(dx: 0.6, dy: 0.6), cornerWidth: W * 0.24, cornerHeight: W * 0.24, transform: nil))
                ctx.strokePath()

            case .bike:
                break

            case .van, .truck, .boss:
                let cabFraction: CGFloat = kind == .van ? 0.27 : (kind == .boss ? 0.11 : 0.22)
                let cabBottom = H * (1 - cabFraction)
                let bodyRect = CGRect(x: W * 0.07, y: H * 0.01, width: W * 0.86, height: H * 0.98)
                gradientFill(ctx, bodyRect, W * 0.20, bodyShades)
                // Parabrisas
                gradientFill(ctx, CGRect(x: W * 0.15, y: cabBottom + H * cabFraction * 0.26,
                                         width: W * 0.70, height: H * cabFraction * 0.44), W * 0.09,
                             [glassBot, glassTop], vertical: true)
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.20))
                ctx.setLineWidth(max(1, W * 0.03))
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: W * 0.22, y: cabBottom + H * cabFraction * 0.46))
                ctx.addLine(to: CGPoint(x: W * 0.38, y: cabBottom + H * cabFraction * 0.62))
                ctx.strokePath()
                // Caja de carga
                let box: RGB = kind == .truck ? RGB(0.88, 0.89, 0.91)
                    : (kind == .boss ? RGB(0.22, 0.24, 0.30) : body.shade(1.10))
                gradientFill(ctx, CGRect(x: W * 0.10, y: H * 0.025, width: W * 0.80, height: cabBottom - H * 0.035),
                             W * 0.10, [box.shade(0.82).cg, box.shade(1.06).cg, box.shade(0.82).cg])
                var y = H * 0.07
                while y < cabBottom - H * 0.05 {
                    fill(ctx, CGRect(x: W * 0.12, y: y, width: W * 0.76, height: max(1, H * 0.006)), 1,
                         CGColor(gray: 0, alpha: 0.13))
                    y += H * 0.07
                }
                fill(ctx, CGRect(x: W * 0.10, y: cabBottom * 0.5, width: W * 0.80, height: H * 0.035), 1, accent.cg)
                if kind == .boss {
                    // Franjas de peligro en la parte trasera
                    for i in 0..<8 {
                        let c = i % 2 == 0 ? CGColor(red: 1, green: 0.80, blue: 0.10, alpha: 1) : CGColor(gray: 0.06, alpha: 1)
                        fill(ctx, CGRect(x: W * 0.10 + CGFloat(i) * W * 0.10, y: H * 0.035, width: W * 0.10, height: H * 0.022), 1, c)
                    }
                }
                // Espejos de cabina
                fill(ctx, CGRect(x: W * 0.01, y: cabBottom + H * cabFraction * 0.30, width: W * 0.08, height: H * 0.035), W * 0.03, body.shade(0.8).cg)
                fill(ctx, CGRect(x: W * 0.91, y: cabBottom + H * cabFraction * 0.30, width: W * 0.08, height: H * 0.035), W * 0.03, body.shade(0.8).cg)
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.18))
                ctx.setLineWidth(1)
                ctx.addPath(CGPath(roundedRect: bodyRect.insetBy(dx: 0.6, dy: 0.6), cornerWidth: W * 0.20, cornerHeight: W * 0.20, transform: nil))
                ctx.strokePath()
            }

            // Faros y pilotos con halo
            let headlight = CGColor(red: 1, green: 0.96, blue: 0.74, alpha: 1)
            let taillight = CGColor(red: 0.95, green: 0.10, blue: 0.10, alpha: 1)
            glowSpot(ctx, center: CGPoint(x: W * 0.22, y: H * 0.968), radius: W * 0.22, color: CGColor(red: 1, green: 0.96, blue: 0.74, alpha: 0.45))
            glowSpot(ctx, center: CGPoint(x: W * 0.78, y: H * 0.968), radius: W * 0.22, color: CGColor(red: 1, green: 0.96, blue: 0.74, alpha: 0.45))
            glowSpot(ctx, center: CGPoint(x: W * 0.22, y: H * 0.032), radius: W * 0.20, color: CGColor(red: 1, green: 0.1, blue: 0.1, alpha: 0.40))
            glowSpot(ctx, center: CGPoint(x: W * 0.78, y: H * 0.032), radius: W * 0.20, color: CGColor(red: 1, green: 0.1, blue: 0.1, alpha: 0.40))
            fill(ctx, CGRect(x: W * 0.12, y: H * 0.952, width: W * 0.20, height: H * 0.028), 2, headlight)
            fill(ctx, CGRect(x: W * 0.68, y: H * 0.952, width: W * 0.20, height: H * 0.028), 2, headlight)
            fill(ctx, CGRect(x: W * 0.12, y: H * 0.018, width: W * 0.20, height: H * 0.024), 2, taillight)
            fill(ctx, CGRect(x: W * 0.68, y: H * 0.018, width: W * 0.20, height: H * 0.024), 2, taillight)
        }
    }

    /// Moto vista desde arriba: rueda delantera y trasera, depósito y piloto con casco.
    private static func drawBike(_ ctx: CGContext, _ W: CGFloat, _ H: CGFloat, _ body: RGB, _ accent: RGB) {
        let tire = CGColor(gray: 0.04, alpha: 1)
        fill(ctx, CGRect(x: W * 0.06, y: 0, width: W * 0.88, height: H * 0.99), W * 0.3, CGColor(gray: 0, alpha: 0.22))
        fill(ctx, CGRect(x: W * 0.36, y: H * 0.02, width: W * 0.28, height: H * 0.30), W * 0.12, tire)
        fill(ctx, CGRect(x: W * 0.36, y: H * 0.68, width: W * 0.28, height: H * 0.30), W * 0.12, tire)
        gradientFill(ctx, CGRect(x: W * 0.28, y: H * 0.20, width: W * 0.44, height: H * 0.62), W * 0.2,
                     [body.shade(0.74).cg, body.shade(1.2).cg, body.shade(0.74).cg])
        fill(ctx, CGRect(x: W * 0.34, y: H * 0.54, width: W * 0.32, height: H * 0.20), W * 0.12, accent.cg)
        fill(ctx, CGRect(x: W * 0.04, y: H * 0.72, width: W * 0.92, height: H * 0.05), W * 0.03, CGColor(gray: 0.12, alpha: 1))
        fill(ctx, CGRect(x: W * 0.20, y: H * 0.28, width: W * 0.60, height: H * 0.30), W * 0.2, CGColor(gray: 0.16, alpha: 1))
        fill(ctx, CGRect(x: W * 0.32, y: H * 0.40, width: W * 0.36, height: H * 0.20), W * 0.16, body.shade(1.3).cg)
        glowSpot(ctx, center: CGPoint(x: W * 0.5, y: H * 0.97), radius: W * 0.40,
                 color: CGColor(red: 1, green: 0.96, blue: 0.74, alpha: 0.5))
        fill(ctx, CGRect(x: W * 0.38, y: H * 0.94, width: W * 0.24, height: H * 0.04), 2,
             CGColor(red: 1, green: 0.96, blue: 0.74, alpha: 1))
        fill(ctx, CGRect(x: W * 0.40, y: H * 0.02, width: W * 0.20, height: H * 0.03), 2,
             CGColor(red: 0.95, green: 0.10, blue: 0.10, alpha: 1))
    }

    /// Pórtico bajo que cruza toda la calzada: hay que agacharse (o saltar).
    static func gantryImage() -> CGImage? {
        render(size: CGSize(width: 256, height: 40)) { ctx in
            fill(ctx, CGRect(x: 0, y: 0, width: 256, height: 40), 4, CGColor(gray: 0, alpha: 0.30))
            var x: CGFloat = 0
            var on = true
            while x < 256 {
                let c = on ? CGColor(red: 1, green: 0.80, blue: 0.10, alpha: 1) : CGColor(gray: 0.06, alpha: 1)
                fill(ctx, CGRect(x: x, y: 10, width: 16, height: 20), 1, c)
                x += 16
                on.toggle()
            }
            fill(ctx, CGRect(x: 0, y: 2, width: 14, height: 36), 3, CGColor(gray: 0.32, alpha: 1))
            fill(ctx, CGRect(x: 242, y: 2, width: 14, height: 36), 3, CGColor(gray: 0.32, alpha: 1))
        }
    }

    /// Peaje: casetas a los lados y barra de cobro, con un brillo dorado.
    static func tollImage() -> CGImage? {
        render(size: CGSize(width: 96, height: 72)) { ctx in
            fill(ctx, CGRect(x: 4, y: 2, width: 88, height: 68), 8, CGColor(gray: 0, alpha: 0.25))
            glowSpot(ctx, center: CGPoint(x: 48, y: 36), radius: 40,
                     color: CGColor(red: 1, green: 0.85, blue: 0.2, alpha: 0.5))
            fill(ctx, CGRect(x: 10, y: 26, width: 76, height: 20), 4, CGColor(red: 0.12, green: 0.45, blue: 0.85, alpha: 1))
            fill(ctx, CGRect(x: 10, y: 33, width: 76, height: 6), 2, CGColor(red: 1, green: 0.85, blue: 0.2, alpha: 1))
            fill(ctx, CGRect(x: 2, y: 10, width: 14, height: 52), 3, CGColor(gray: 0.7, alpha: 1))
            fill(ctx, CGRect(x: 80, y: 10, width: 14, height: 52), 3, CGColor(gray: 0.7, alpha: 1))
        }
    }

    // MARK: Decoración y efectos

    static func treeImage(color: RGB) -> CGImage? {
        render(size: CGSize(width: 64, height: 64)) { ctx in
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.24))
            ctx.addPath(blobPath(center: CGPoint(x: 36, y: 28), rx: 27, ry: 26, seed: 1.3, amp: 0.07))
            ctx.fillPath()
            ctx.setFillColor(color.shade(0.66).cg)
            ctx.addPath(blobPath(center: CGPoint(x: 31, y: 34), rx: 27, ry: 27, seed: 0.4, amp: 0.10))
            ctx.fillPath()
            ctx.setFillColor(color.shade(0.88).cg)
            ctx.addPath(blobPath(center: CGPoint(x: 30, y: 36), rx: 21, ry: 21, seed: 2.2, amp: 0.12))
            ctx.fillPath()
            ctx.setFillColor(color.cg)
            ctx.addPath(blobPath(center: CGPoint(x: 28, y: 39), rx: 14, ry: 14, seed: 3.1, amp: 0.14))
            ctx.fillPath()
            ctx.setFillColor(color.shade(1.32).cg)
            ctx.addPath(blobPath(center: CGPoint(x: 24, y: 43), rx: 6, ry: 5.5, seed: 4.0, amp: 0.15))
            ctx.fillPath()
        }
    }

    /// Mosaico de asfalto con granulado y huellas de neumático por carril.
    /// Tiene la altura de la pantalla y enlaza consigo mismo en vertical.
    static func asphaltImage(size: CGSize, laneW: CGFloat, lanes: Int, base: RGB, seed: UInt64) -> CGImage? {
        render(size: size, scale: 1) { ctx in
            ctx.setShouldAntialias(false)
            var g = SplitMix64(seed: seed)
            // Huellas de rueda
            for lane in 0..<lanes {
                let cx = laneW * (CGFloat(lane) + 0.5)
                for off in [-0.24, 0.24] {
                    ctx.setFillColor(CGColor(gray: 0, alpha: 0.07))
                    ctx.fill(CGRect(x: cx + CGFloat(off) * laneW - laneW * 0.07, y: 0, width: laneW * 0.14, height: size.height))
                }
            }
            // Granulado
            let count = Int(size.width * size.height / 55)
            for _ in 0..<count {
                let x = CGFloat(Double.random(in: 0..<1, using: &g)) * size.width
                let y = CGFloat(Double.random(in: 0..<1, using: &g)) * size.height
                let light = Double.random(in: 0..<1, using: &g) < 0.45
                let a = 0.05 + Double.random(in: 0..<1, using: &g) * 0.10
                let d = 1 + CGFloat(Int(Double.random(in: 0..<1, using: &g) * 2.2))
                ctx.setFillColor(light ? CGColor(gray: 1, alpha: a) : CGColor(gray: 0, alpha: a * 1.4))
                ctx.fill(CGRect(x: x, y: y, width: d, height: d))
            }
            // Parches y juntas de asfalto
            for _ in 0..<6 {
                let w = laneW * CGFloat(0.4 + Double.random(in: 0..<1, using: &g) * 0.9)
                let h = size.height * CGFloat(0.02 + Double.random(in: 0..<1, using: &g) * 0.04)
                let x = CGFloat(Double.random(in: 0..<1, using: &g)) * (size.width - w)
                let y = CGFloat(Double.random(in: 0..<1, using: &g)) * (size.height - h)
                ctx.setFillColor(CGColor(gray: Double.random(in: 0..<1, using: &g) < 0.5 ? 0 : 1, alpha: 0.035))
                ctx.fill(CGRect(x: x, y: y, width: w, height: h))
            }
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
            let c = CGPoint(x: 32, y: 24)
            // Halo de asfalto agrietado
            ctx.setFillColor(CGColor(gray: 0.05, alpha: 0.35))
            ctx.addPath(blobPath(center: CGPoint(x: 32, y: 22), rx: 31, ry: 21, seed: 0.7, amp: 0.07))
            ctx.fillPath()
            // Borde de gravilla clara
            ctx.setFillColor(CGColor(gray: 0.46, alpha: 1))
            ctx.addPath(blobPath(center: c, rx: 28, ry: 19, seed: 1.9, amp: 0.09))
            ctx.fillPath()
            // Pared interior
            ctx.setFillColor(CGColor(gray: 0.20, alpha: 1))
            ctx.addPath(blobPath(center: CGPoint(x: 32, y: 24.5), rx: 24, ry: 15.5, seed: 2.6, amp: 0.10))
            ctx.fillPath()
            // Fondo oscuro
            ctx.setFillColor(CGColor(gray: 0.04, alpha: 1))
            ctx.addPath(blobPath(center: CGPoint(x: 33, y: 26), rx: 18, ry: 10.5, seed: 3.4, amp: 0.12))
            ctx.fillPath()
            // Labio inferior iluminado
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.18))
            ctx.setLineWidth(2)
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: 32, y: 25), radius: 20, startAngle: .pi * 1.12, endAngle: .pi * 1.88, clockwise: false)
            ctx.strokePath()
            // Piedrecillas sueltas
            ctx.setFillColor(CGColor(gray: 0.55, alpha: 0.9))
            for p in [CGPoint(x: 7, y: 14), CGPoint(x: 55, y: 33), CGPoint(x: 50, y: 8), CGPoint(x: 12, y: 36)] {
                ctx.fillEllipse(in: CGRect(x: p.x, y: p.y, width: 3.2, height: 2.6))
            }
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
            // Sombra y laterales
            fill(ctx, CGRect(x: 6, y: 1, width: 56, height: 74), 8, CGColor(gray: 0, alpha: 0.34))
            fill(ctx, CGRect(x: 2, y: 5, width: 56, height: 72), 8, CGColor(red: 0.20, green: 0.21, blue: 0.25, alpha: 1))
            // Superficie inclinada: oscura abajo (suelo), clara arriba (borde alto)
            gradientFill(ctx, CGRect(x: 6, y: 9, width: 48, height: 64), 5,
                         [CGColor(red: 0.36, green: 0.38, blue: 0.43, alpha: 1),
                          CGColor(red: 0.78, green: 0.80, blue: 0.85, alpha: 1)], vertical: true)
            // Raíles laterales amarillos
            fill(ctx, CGRect(x: 2, y: 8, width: 5, height: 66), 2, CGColor(red: 1.0, green: 0.78, blue: 0.10, alpha: 1))
            fill(ctx, CGRect(x: 53, y: 8, width: 5, height: 66), 2, CGColor(red: 1.0, green: 0.78, blue: 0.10, alpha: 1))

            // Chevrones de impulso
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(4.5)
            for (i, y) in [16.0, 28.0, 40.0].enumerated() {
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.45 + 0.18 * CGFloat(i)))
                ctx.move(to: CGPoint(x: 19, y: y))
                ctx.addLine(to: CGPoint(x: 30, y: y + 9))
                ctx.addLine(to: CGPoint(x: 41, y: y))
                ctx.strokePath()
            }

            // Franja de aviso en el borde alto
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 2, y: 62, width: 56, height: 15))
            ctx.setFillColor(CGColor(gray: 0.08, alpha: 1))
            ctx.fill(CGRect(x: 2, y: 62, width: 56, height: 15))
            ctx.setStrokeColor(CGColor(red: 1.0, green: 0.80, blue: 0.10, alpha: 1))
            ctx.setLineWidth(7)
            ctx.setLineCap(.butt)
            var x: CGFloat = -20
            while x < 80 {
                ctx.move(to: CGPoint(x: x, y: 60))
                ctx.addLine(to: CGPoint(x: x + 18, y: 80))
                ctx.strokePath()
                x += 14
            }
            ctx.restoreGState()

            // Brillo del labio
            fill(ctx, CGRect(x: 4, y: 60, width: 52, height: 2), 1, CGColor(gray: 1, alpha: 0.5))
        }
    }

    static func oilImage() -> CGImage? {
        render(size: CGSize(width: 64, height: 48)) { ctx in
            ctx.setFillColor(CGColor(gray: 0.02, alpha: 0.92))
            ctx.addPath(blobPath(center: CGPoint(x: 32, y: 24), rx: 29, ry: 20, seed: 0.9, amp: 0.13))
            ctx.fillPath()
            ctx.setFillColor(CGColor(gray: 0.0, alpha: 0.9))
            ctx.addPath(blobPath(center: CGPoint(x: 30, y: 26), rx: 21, ry: 13, seed: 2.4, amp: 0.15))
            ctx.fillPath()
            // Irisaciones
            let sheens: [(CGPoint, CGColor)] = [
                (CGPoint(x: 22, y: 30), CGColor(red: 0.55, green: 0.25, blue: 0.85, alpha: 0.45)),
                (CGPoint(x: 38, y: 22), CGColor(red: 0.15, green: 0.70, blue: 0.75, alpha: 0.45)),
                (CGPoint(x: 30, y: 18), CGColor(red: 0.85, green: 0.55, blue: 0.20, alpha: 0.35))
            ]
            for (c, col) in sheens {
                glowSpot(ctx, center: c, radius: 12, color: col)
            }
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.22))
            ctx.fillEllipse(in: CGRect(x: 14, y: 31, width: 12, height: 4))
        }
    }

    /// Flecha blanca de desvío en diagonal, como las que cierran un carril en las autopistas.
    static func arrowImage(left: Bool) -> CGImage? {
        render(size: CGSize(width: 64, height: 96)) { ctx in
            if !left {
                ctx.translateBy(x: 64, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
            let white = CGColor(gray: 0.96, alpha: 0.95)
            ctx.setStrokeColor(white)
            ctx.setLineWidth(11)
            ctx.setLineCap(.butt)
            ctx.move(to: CGPoint(x: 47, y: 4))
            ctx.addLine(to: CGPoint(x: 30, y: 64))
            ctx.strokePath()
            ctx.setFillColor(white)
            ctx.move(to: CGPoint(x: 21, y: 92))
            ctx.addLine(to: CGPoint(x: 44, y: 68))
            ctx.addLine(to: CGPoint(x: 15, y: 59))
            ctx.closePath()
            ctx.fillPath()
        }
    }

    // MARK: Rotulación de vehículos de emergencia

    private static func drawFitText(_ ctx: CGContext, _ text: String, center: CGPoint, maxWidth: CGFloat,
                                    maxSize: CGFloat, color: CGColor) {
        func line(_ size: CGFloat) -> CTLine {
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
            let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color]
            let str = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary)!
            return CTLineCreateWithAttributedString(str)
        }
        var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
        let probe = line(100)
        let w100 = CGFloat(CTLineGetTypographicBounds(probe, &asc, &desc, &lead))
        let size = min(maxSize, 100 * maxWidth / max(1, w100))
        let l = line(size)
        let w = CGFloat(CTLineGetTypographicBounds(l, &asc, &desc, &lead))
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: center.x - w / 2, y: center.y - (asc - desc) / 2)
        CTLineDraw(l, ctx)
    }

    /// Banda de paralelogramos alternos (rojo y blanco/amarillo) como en los vehículos de emergencia.
    private static func checkerBand(_ ctx: CGContext, x0: CGFloat, x1: CGFloat, y: CGFloat, h: CGFloat,
                                    cell: CGFloat, slant: CGFloat, a: CGColor, b: CGColor) {
        var x = x0
        var i = 0
        while x < x1 {
            let xr = min(x1, x + cell)
            ctx.setFillColor(i % 2 == 0 ? a : b)
            ctx.move(to: CGPoint(x: x, y: y))
            ctx.addLine(to: CGPoint(x: xr, y: y))
            ctx.addLine(to: CGPoint(x: xr + slant, y: y + h))
            ctx.addLine(to: CGPoint(x: x + slant, y: y + h))
            ctx.closePath()
            ctx.fillPath()
            x += cell
            i += 1
        }
    }

    /// Rotulación lateral: 0 ambulancia (Ambulància), 1 Mossos d'Esquadra, 2 Bombers.
    /// El fondo es transparente: se pega sobre la carrocería del color del servicio.
    static func serviceDecalImage(service: Int, aspect: CGFloat, variant: Int = 0) -> CGImage? {
        let W: CGFloat = 512
        let H = max(64, W / max(0.3, aspect))
        return render(size: CGSize(width: W, height: H), scale: 2) { ctx in
            let red = CGColor(red: 0.82, green: 0.10, blue: 0.12, alpha: 1)
            let white = CGColor(gray: 0.97, alpha: 1)
            let blue = CGColor(red: 0.07, green: 0.16, blue: 0.52, alpha: 1)
            let yellow = CGColor(red: 0.98, green: 0.80, blue: 0.10, alpha: 1)
            let green = CGColor(red: 0.05, green: 0.52, blue: 0.34, alpha: 1)
            switch service {
            case 1:
                // Mossos: 0 y 1 patrulla SUV (la 1 con frontal amarillo de Trànsit), 2 furgón blanco, 3 furgón azul oscuro
                let ink: CGColor = variant == 3 ? white : blue
                if variant != 3 {
                    ctx.setFillColor(blue)
                    ctx.move(to: CGPoint(x: 0, y: H * 0.80))
                    ctx.addLine(to: CGPoint(x: W, y: H * 0.93))
                    ctx.addLine(to: CGPoint(x: W, y: H))
                    ctx.addLine(to: CGPoint(x: 0, y: H))
                    ctx.closePath()
                    ctx.fillPath()
                    // Cuña azul en diagonal a la altura de las puertas, con un filete rojo
                    ctx.move(to: CGPoint(x: W * 0.36, y: H * 0.80))
                    ctx.addLine(to: CGPoint(x: W * 0.64, y: H * 0.80))
                    ctx.addLine(to: CGPoint(x: W * 0.58, y: H * 0.64))
                    ctx.addLine(to: CGPoint(x: W * 0.40, y: H * 0.64))
                    ctx.closePath()
                    ctx.fillPath()
                    ctx.setFillColor(red)
                    ctx.move(to: CGPoint(x: W * 0.34, y: H * 0.80))
                    ctx.addLine(to: CGPoint(x: W * 0.355, y: H * 0.80))
                    ctx.addLine(to: CGPoint(x: W * 0.395, y: H * 0.64))
                    ctx.addLine(to: CGPoint(x: W * 0.38, y: H * 0.64))
                    ctx.closePath()
                    ctx.fillPath()
                }
                if variant == 1 {
                    // Patrulla de Trànsit: aleta delantera y paragolpes amarillos, franja amarilla bajo la cuña
                    ctx.setFillColor(yellow)
                    ctx.fill(CGRect(x: W * 0.82, y: 0, width: W * 0.18, height: H * 0.78))
                    ctx.fill(CGRect(x: 0, y: 0, width: W * 0.04, height: H * 0.78))
                    ctx.move(to: CGPoint(x: W * 0.40, y: H * 0.64))
                    ctx.addLine(to: CGPoint(x: W * 0.60, y: H * 0.64))
                    ctx.addLine(to: CGPoint(x: W * 0.55, y: H * 0.56))
                    ctx.addLine(to: CGPoint(x: W * 0.42, y: H * 0.56))
                    ctx.closePath()
                    ctx.fillPath()
                }
                // Distintivo 112
                let rd = CGRect(x: W * 0.05, y: H * 0.50, width: min(W, H) * 0.20, height: min(W, H) * 0.20)
                ctx.setFillColor(white)
                ctx.fillEllipse(in: rd)
                drawFitText(ctx, "112", center: CGPoint(x: rd.midX, y: rd.midY), maxWidth: rd.width * 0.7,
                            maxSize: rd.height * 0.4, color: CGColor(gray: 0.1, alpha: 1))
                drawFitText(ctx, "mossos d'esquadra", center: CGPoint(x: W * 0.50, y: H * (variant == 3 ? 0.40 : 0.46)),
                            maxWidth: W * 0.62, maxSize: H * 0.26, color: ink)
                drawFitText(ctx, "policia", center: CGPoint(x: W * (variant == 1 ? 0.91 : 0.20), y: H * 0.66),
                            maxWidth: W * 0.14, maxSize: H * 0.12, color: variant == 1 ? blue : ink)
                if variant == 3 {
                    // Furgón de ARRO/BRIMO: faldón con banda roja y blanca
                    checkerBand(ctx, x0: W * 0.04, x1: W * 0.96, y: H * 0.07, h: H * 0.10, cell: W * 0.04,
                                slant: H * 0.05, a: red, b: white)
                } else {
                    checkerBand(ctx, x0: W * 0.16, x1: W * 0.86, y: H * 0.20, h: H * 0.2, cell: W * 0.045,
                                slant: H * 0.1, a: red, b: white)
                }
            case 0:
                // Franjas verdes en diagonal, cruz azul de la vida, texto y banda inferior roja y amarilla
                ctx.setFillColor(green)
                ctx.move(to: CGPoint(x: W * 0.30, y: 0))
                ctx.addLine(to: CGPoint(x: W * 0.58, y: 0))
                ctx.addLine(to: CGPoint(x: W * 1.0, y: H * 0.42))
                ctx.addLine(to: CGPoint(x: W * 1.0, y: H * 0.62))
                ctx.closePath()
                ctx.fillPath()
                ctx.move(to: CGPoint(x: 0, y: H * 0.26))
                ctx.addLine(to: CGPoint(x: W * 0.12, y: 0))
                ctx.addLine(to: CGPoint(x: W * 0.24, y: 0))
                ctx.addLine(to: CGPoint(x: 0, y: H * 0.46))
                ctx.closePath()
                ctx.fillPath()
                drawFitText(ctx, "AMBULÀNCIA", center: CGPoint(x: W * 0.5, y: H * 0.86), maxWidth: W * 0.66,
                            maxSize: H * 0.13, color: CGColor(gray: 0.08, alpha: 1))
                // Ventanilla oscura de la puerta con la estrella de la vida
                ctx.setFillColor(CGColor(red: 0.07, green: 0.10, blue: 0.14, alpha: 0.95))
                ctx.fill(CGRect(x: W * 0.46, y: H * 0.50, width: W * 0.30, height: H * 0.28))
                // Estrella de la vida (azul)
                let c = CGPoint(x: W * 0.61, y: H * 0.64)
                let r = min(W, H) * 0.10
                ctx.setFillColor(CGColor(red: 0.10, green: 0.35, blue: 0.85, alpha: 1))
                for k in 0..<3 {
                    ctx.saveGState()
                    ctx.translateBy(x: c.x, y: c.y)
                    ctx.rotate(by: CGFloat(k) * .pi / 3)
                    ctx.fill(CGRect(x: -r * 0.16, y: -r, width: r * 0.32, height: r * 2))
                    ctx.restoreGState()
                }
                // Distintivo 112
                ctx.setFillColor(CGColor(red: 0.10, green: 0.35, blue: 0.85, alpha: 1))
                let d = CGRect(x: W * 0.16, y: H * 0.50, width: min(W, H) * 0.26, height: min(W, H) * 0.26)
                ctx.setFillColor(white)
                ctx.fillEllipse(in: d)
                drawFitText(ctx, "112", center: CGPoint(x: d.midX, y: d.midY + d.height * 0.06), maxWidth: d.width * 0.7,
                            maxSize: d.height * 0.34, color: CGColor(gray: 0.1, alpha: 1))
                drawFitText(ctx, "emergències", center: CGPoint(x: d.midX, y: d.midY - d.height * 0.22), maxWidth: d.width * 0.8,
                            maxSize: d.height * 0.12, color: CGColor(gray: 0.1, alpha: 1))
                drawFitText(ctx, "emergències mèdiques", center: CGPoint(x: W * 0.52, y: H * 0.40), maxWidth: W * 0.34,
                            maxSize: H * 0.05, color: CGColor(gray: 0.1, alpha: 1))
                drawFitText(ctx, "Generalitat de Catalunya", center: CGPoint(x: W * 0.28, y: H * 0.30), maxWidth: W * 0.30,
                            maxSize: H * 0.04, color: CGColor(gray: 0.1, alpha: 1))
                // Faldón oscuro y banda de cuadros rojos y amarillos
                ctx.setFillColor(CGColor(gray: 0.10, alpha: 1))
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.09))
                checkerBand(ctx, x0: 0, x1: W * 0.98, y: H * 0.09, h: H * 0.06, cell: W * 0.04,
                            slant: H * 0.03, a: red, b: yellow)
            default:
                // Bomberos: persiana gris, triángulo amarillo 112, texto blanco y banda blanca y roja
                ctx.setFillColor(CGColor(gray: 0.78, alpha: 1))
                ctx.fill(CGRect(x: W * 0.50, y: H * 0.30, width: W * 0.42, height: H * 0.50))
                ctx.setStrokeColor(CGColor(gray: 0.55, alpha: 1))
                ctx.setLineWidth(1.5)
                for k in 1..<8 {
                    let y = H * 0.30 + H * 0.50 * CGFloat(k) / 8
                    ctx.move(to: CGPoint(x: W * 0.50, y: y))
                    ctx.addLine(to: CGPoint(x: W * 0.92, y: y))
                }
                ctx.strokePath()
                ctx.setFillColor(yellow)
                ctx.move(to: CGPoint(x: W * 0.08, y: H * 0.80))
                ctx.addLine(to: CGPoint(x: W * 0.34, y: H * 0.80))
                ctx.addLine(to: CGPoint(x: W * 0.21, y: H * 0.50))
                ctx.closePath()
                ctx.fillPath()
                drawFitText(ctx, "112", center: CGPoint(x: W * 0.21, y: H * 0.70), maxWidth: W * 0.1,
                            maxSize: H * 0.1, color: CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1))
                drawFitText(ctx, "bombers", center: CGPoint(x: W * 0.21, y: H * 0.38), maxWidth: W * 0.28,
                            maxSize: H * 0.1, color: white)
                drawFitText(ctx, "de la Generalitat", center: CGPoint(x: W * 0.21, y: H * 0.29), maxWidth: W * 0.28,
                            maxSize: H * 0.05, color: white)
                checkerBand(ctx, x0: 0, x1: W * 0.98, y: H * 0.10, h: H * 0.08, cell: W * 0.035,
                            slant: 0, a: white, b: red)
                checkerBand(ctx, x0: 0, x1: W * 0.98, y: H * 0.90, h: H * 0.05, cell: W * 0.05,
                            slant: H * 0.03, a: yellow, b: red)
            }
        }
    }

    /// Rotulación trasera (la cara que más se ve desde la cámara): chevrones y siglas.
    static func serviceRearImage(service: Int, aspect: CGFloat, variant: Int = 0) -> CGImage? {
        let W: CGFloat = 256
        let H = max(48, W / max(0.3, aspect))
        return render(size: CGSize(width: W, height: H), scale: 2) { ctx in
            let red = CGColor(red: 0.82, green: 0.10, blue: 0.12, alpha: 1)
            let white = CGColor(gray: 0.97, alpha: 1)
            let blue = CGColor(red: 0.07, green: 0.16, blue: 0.52, alpha: 1)
            let yellow = CGColor(red: 0.98, green: 0.80, blue: 0.10, alpha: 1)
            func chevrons(y: CGFloat, h: CGFloat, a: CGColor, b: CGColor) {
                let cell = W * 0.09
                let half = W / 2
                checkerBand(ctx, x0: 0, x1: half, y: y, h: h, cell: cell, slant: h * 0.6, a: a, b: b)
                checkerBand(ctx, x0: half, x1: W, y: y, h: h, cell: cell, slant: -h * 0.6, a: b, b: a)
            }
            switch service {
            case 0:
                // Puertas traseras: texto especular arriba, ventana oscura con estrella, 112 y chevrones grandes
                ctx.saveGState()
                ctx.translateBy(x: W, y: 0)
                ctx.scaleBy(x: -1, y: 1)
                drawFitText(ctx, "AMBULÀNCIA", center: CGPoint(x: W * 0.5, y: H * 0.94), maxWidth: W * 0.7,
                            maxSize: H * 0.07, color: CGColor(gray: 0.08, alpha: 1))
                ctx.restoreGState()
                ctx.setFillColor(CGColor(red: 0.07, green: 0.10, blue: 0.14, alpha: 0.95))
                ctx.fill(CGRect(x: W * 0.08, y: H * 0.50, width: W * 0.84, height: H * 0.38))
                ctx.setFillColor(CGColor(red: 0.10, green: 0.35, blue: 0.85, alpha: 1))
                let sc = CGPoint(x: W * 0.30, y: H * 0.69)
                let sr = H * 0.15
                for k in 0..<3 {
                    ctx.saveGState()
                    ctx.translateBy(x: sc.x, y: sc.y)
                    ctx.rotate(by: CGFloat(k) * .pi / 3)
                    ctx.fill(CGRect(x: -sr * 0.16, y: -sr, width: sr * 0.32, height: sr * 2))
                    ctx.restoreGState()
                }
                ctx.setFillColor(white)
                ctx.fillEllipse(in: CGRect(x: W * 0.72, y: H * 0.74, width: H * 0.12, height: H * 0.12))
                drawFitText(ctx, "112", center: CGPoint(x: W * 0.72 + H * 0.06, y: H * 0.80), maxWidth: H * 0.09,
                            maxSize: H * 0.05, color: blue)
                chevrons(y: H * 0.04, h: H * 0.40, a: red, b: yellow)
            case 1:
                chevrons(y: H * 0.06, h: H * 0.55, a: red, b: white)
                drawFitText(ctx, "POLICIA", center: CGPoint(x: W * 0.5, y: H * 0.82), maxWidth: W * 0.6,
                            maxSize: H * 0.22, color: blue)
            default:
                chevrons(y: H * 0.06, h: H * 0.20, a: red, b: white)
                drawFitText(ctx, "bombers", center: CGPoint(x: W * 0.5, y: H * 0.62), maxWidth: W * 0.5,
                            maxSize: H * 0.12, color: white)
                chevrons(y: H * 0.88, h: H * 0.09, a: yellow, b: red)
            }
        }
    }

    /// Panel direccional de chevrones rojos y blancos de las obras (apunta a la derecha o a la izquierda).
    static func chevronImage(right: Bool) -> CGImage? {
        render(size: CGSize(width: 192, height: 64)) { ctx in
            ctx.setFillColor(CGColor(gray: 0.96, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 192, height: 64))
            ctx.setFillColor(CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1))
            var x: CGFloat = -20
            while x < 200 {
                let d: CGFloat = right ? 1 : -1
                let x0 = right ? x : 192 - x
                ctx.move(to: CGPoint(x: x0, y: 0))
                ctx.addLine(to: CGPoint(x: x0 + 26 * d, y: 32))
                ctx.addLine(to: CGPoint(x: x0, y: 64))
                ctx.addLine(to: CGPoint(x: x0 + 14 * d, y: 64))
                ctx.addLine(to: CGPoint(x: x0 + 40 * d, y: 32))
                ctx.addLine(to: CGPoint(x: x0 + 14 * d, y: 0))
                ctx.closePath()
                ctx.fillPath()
                x += 48
            }
            ctx.setStrokeColor(CGColor(gray: 0.1, alpha: 1))
            ctx.setLineWidth(5)
            ctx.stroke(CGRect(x: 2.5, y: 2.5, width: 187, height: 59))
        }
    }

    /// Copa de árbol pintada con volumen y luz (se usa en planos cruzados).
    /// Frondoso: racimo de bolas con luz arriba a la izquierda y hojas sueltas. Conífera: pisos en zigzag, con nieve opcional.
    static func crownImage(base: RGB, conifer: Bool, snow: Bool, seed: UInt64) -> CGImage? {
        render(size: CGSize(width: 256, height: 256), scale: 1) { ctx in
            var g = SplitMix64(seed: seed)
            func rnd() -> CGFloat { CGFloat(Double.random(in: 0..<1, using: &g)) }
            let space = CGColorSpaceCreateDeviceRGB()
            if !conifer {
                // Sombra de fondo para dar profundidad
                ctx.setFillColor(base.shade(0.5).cg)
                ctx.fillEllipse(in: CGRect(x: 28, y: 36, width: 200, height: 176))
                for _ in 0..<20 {
                    let cx = 128 + (rnd() - 0.5) * 120
                    let cy = 128 + (rnd() - 0.5) * 100
                    let r = 36 + rnd() * 30
                    let colors = [base.shade(1.5).cg, base.shade(1.05).cg, base.shade(0.62).cg] as CFArray
                    guard let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.5, 1]) else { continue }
                    ctx.saveGState()
                    ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                    ctx.clip()
                    ctx.drawRadialGradient(grad, startCenter: CGPoint(x: cx - r * 0.35, y: cy + r * 0.35), startRadius: 0,
                                           endCenter: CGPoint(x: cx, y: cy), endRadius: r * 1.05, options: [])
                    ctx.restoreGState()
                }
                // Hojas sueltas que rompen el contorno
                for _ in 0..<260 {
                    let a = rnd() * .pi * 2
                    let d = sqrt(rnd())
                    let x = 128 + cos(a) * 104 * d
                    let y = 128 + sin(a) * 92 * d
                    let r = 2.5 + rnd() * 4.5
                    let light = rnd() < 0.5
                    ctx.setFillColor((light ? base.shade(1.6) : base.shade(0.55)).cg.copy(alpha: 0.55) ?? base.cg)
                    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                }
            } else {
                for t in 0..<4 {
                    let yb = 14 + CGFloat(t) * 52
                    let half: CGFloat = (112 - CGFloat(t) * 24)
                    let top = yb + 104
                    let path = CGMutablePath()
                    path.move(to: CGPoint(x: 128, y: top))
                    let teeth = 6
                    path.addLine(to: CGPoint(x: 128 + half, y: yb + 10))
                    for i in 0..<teeth {
                        let x0 = 128 + half - CGFloat(i) * (half * 2 / CGFloat(teeth))
                        let x1 = x0 - half * 2 / CGFloat(teeth)
                        path.addLine(to: CGPoint(x: (x0 + x1) / 2, y: yb - 4))
                        path.addLine(to: CGPoint(x: x1, y: yb + 10))
                    }
                    path.closeSubpath()
                    ctx.saveGState()
                    ctx.addPath(path)
                    ctx.clip()
                    let colors = [base.shade(1.45).cg, base.shade(0.62).cg] as CFArray
                    if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                        ctx.drawLinearGradient(grad, start: CGPoint(x: 100, y: top), end: CGPoint(x: 160, y: yb - 4), options: [])
                    }
                    // Mitad derecha en sombra
                    ctx.setFillColor(CGColor(gray: 0, alpha: 0.2))
                    ctx.fill(CGRect(x: 128, y: yb - 6, width: half, height: 120))
                    // Ramas: rayitas más claras
                    ctx.setStrokeColor(base.shade(1.7).cg.copy(alpha: 0.35) ?? base.cg)
                    ctx.setLineWidth(2)
                    for _ in 0..<14 {
                        let sx = 128 + (rnd() - 0.5) * half * 1.2
                        let sy = yb + 20 + rnd() * 60
                        ctx.move(to: CGPoint(x: sx, y: sy))
                        ctx.addLine(to: CGPoint(x: sx + (rnd() - 0.5) * 22, y: sy - 16 - rnd() * 10))
                    }
                    ctx.strokePath()
                    if snow {
                        ctx.setFillColor(CGColor(gray: 0.97, alpha: 0.95))
                        ctx.move(to: CGPoint(x: 128, y: top + 2))
                        ctx.addLine(to: CGPoint(x: 128 + half * 0.62, y: top - 42))
                        ctx.addLine(to: CGPoint(x: 128 + half * 0.30, y: top - 36))
                        ctx.addLine(to: CGPoint(x: 128, y: top - 50))
                        ctx.addLine(to: CGPoint(x: 128 - half * 0.30, y: top - 38))
                        ctx.addLine(to: CGPoint(x: 128 - half * 0.62, y: top - 42))
                        ctx.closePath()
                        ctx.fillPath()
                    }
                    ctx.restoreGState()
                }
            }
        }
    }

    static func puddleImage() -> CGImage? {
        render(size: CGSize(width: 64, height: 48)) { ctx in
            ctx.setFillColor(CGColor(red: 0.20, green: 0.38, blue: 0.55, alpha: 0.78))
            ctx.addPath(blobPath(center: CGPoint(x: 32, y: 24), rx: 29, ry: 20, seed: 1.7, amp: 0.14))
            ctx.fillPath()
            ctx.setFillColor(CGColor(red: 0.42, green: 0.65, blue: 0.85, alpha: 0.5))
            ctx.addPath(blobPath(center: CGPoint(x: 28, y: 27), rx: 18, ry: 10, seed: 3.1, amp: 0.15))
            ctx.fillPath()
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.35))
            ctx.fillEllipse(in: CGRect(x: 16, y: 30, width: 14, height: 4))
        }
    }

    static func conesImage() -> CGImage? {
        render(size: CGSize(width: 64, height: 40)) { ctx in
            let spots = [CGPoint(x: 14, y: 20), CGPoint(x: 32, y: 20), CGPoint(x: 50, y: 20)]
            for c in spots {
                ctx.setFillColor(CGColor(gray: 0, alpha: 0.30))
                ctx.fillEllipse(in: CGRect(x: c.x - 9, y: c.y - 12, width: 20, height: 20))
                ctx.setFillColor(CGColor(gray: 0.12, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: c.x - 10, y: c.y - 10, width: 20, height: 20))
                ctx.setFillColor(CGColor(red: 1.0, green: 0.45, blue: 0.08, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
                ctx.fillEllipse(in: CGRect(x: c.x - 5.5, y: c.y - 5.5, width: 11, height: 11))
                ctx.setFillColor(CGColor(red: 1.0, green: 0.45, blue: 0.08, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6))
            }
        }
    }

    static func coinImage() -> CGImage? {
        render(size: CGSize(width: 48, height: 48)) { ctx in
            let c = CGPoint(x: 23, y: 25)
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.28))
            ctx.fillEllipse(in: CGRect(x: 6, y: 2, width: 40, height: 40))
            glowSpot(ctx, center: c, radius: 24, color: CGColor(red: 1, green: 0.85, blue: 0.3, alpha: 0.30))

            // Canto y cara con degradado
            ctx.setFillColor(CGColor(red: 0.62, green: 0.38, blue: 0.04, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 3, y: 5, width: 40, height: 40))
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: 5, y: 7, width: 36, height: 36))
            ctx.clip()
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [CGColor(red: 1.0, green: 0.93, blue: 0.50, alpha: 1),
                                           CGColor(red: 0.96, green: 0.68, blue: 0.10, alpha: 1)] as CFArray,
                                  locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: 8, y: 42), end: CGPoint(x: 38, y: 8), options: [])
            }
            ctx.restoreGState()

            // Anillo y estrella grabada
            ctx.setStrokeColor(CGColor(red: 0.80, green: 0.52, blue: 0.06, alpha: 1))
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in: CGRect(x: 9, y: 11, width: 28, height: 28))
            ctx.setFillColor(CGColor(red: 0.84, green: 0.56, blue: 0.07, alpha: 1))
            ctx.addPath(starPath(center: c, outer: 8.5, inner: 3.6))
            ctx.fillPath()
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.55))
            ctx.fillEllipse(in: CGRect(x: 10, y: 31, width: 7, height: 6))
        }
    }

    static func powerImage(_ kind: PowerKind) -> CGImage? {
        render(size: CGSize(width: 64, height: 64)) { ctx in
            let c = CGPoint(x: 32, y: 32)
            let col = kind.color
            glowSpot(ctx, center: c, radius: 32, color: col.cg.copy(alpha: 0.55) ?? col.cg)
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.35))
            ctx.fillEllipse(in: CGRect(x: 10, y: 8, width: 46, height: 46))
            gradientFill(ctx, CGRect(x: 8, y: 10, width: 46, height: 46), 23,
                         [col.shade(1.35).cg, col.shade(0.75).cg], vertical: true)
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
            ctx.setLineWidth(2.5)
            ctx.strokeEllipse(in: CGRect(x: 9.5, y: 11.5, width: 43, height: 43))

            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            switch kind {
            case .magnet:
                ctx.setLineWidth(8)
                ctx.addArc(center: CGPoint(x: 31, y: 33), radius: 10, startAngle: .pi, endAngle: 0, clockwise: true)
                ctx.move(to: CGPoint(x: 21, y: 33))
                ctx.addLine(to: CGPoint(x: 21, y: 22))
                ctx.move(to: CGPoint(x: 41, y: 33))
                ctx.addLine(to: CGPoint(x: 41, y: 22))
                ctx.strokePath()
            case .shield:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 31, y: 48))
                p.addLine(to: CGPoint(x: 44, y: 43))
                p.addLine(to: CGPoint(x: 44, y: 32))
                p.addQuadCurve(to: CGPoint(x: 31, y: 16), control: CGPoint(x: 43, y: 21))
                p.addQuadCurve(to: CGPoint(x: 18, y: 32), control: CGPoint(x: 19, y: 21))
                p.addLine(to: CGPoint(x: 18, y: 43))
                p.closeSubpath()
                ctx.addPath(p)
                ctx.fillPath()
            case .turbo:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 36, y: 50))
                p.addLine(to: CGPoint(x: 21, y: 31))
                p.addLine(to: CGPoint(x: 30, y: 31))
                p.addLine(to: CGPoint(x: 26, y: 15))
                p.addLine(to: CGPoint(x: 43, y: 35))
                p.addLine(to: CGPoint(x: 33, y: 35))
                p.closeSubpath()
                ctx.addPath(p)
                ctx.fillPath()
            case .repair:
                ctx.fillEllipse(in: CGRect(x: 18.5, y: 29, width: 14, height: 14))
                ctx.fillEllipse(in: CGRect(x: 31.5, y: 29, width: 14, height: 14))
                let t = CGMutablePath()
                t.move(to: CGPoint(x: 19.5, y: 34))
                t.addLine(to: CGPoint(x: 44.5, y: 34))
                t.addLine(to: CGPoint(x: 32, y: 17))
                t.closeSubpath()
                ctx.addPath(t)
                ctx.fillPath()
            case .double:
                ctx.setLineWidth(5)
                ctx.move(to: CGPoint(x: 21, y: 38)); ctx.addLine(to: CGPoint(x: 31, y: 28))
                ctx.move(to: CGPoint(x: 31, y: 38)); ctx.addLine(to: CGPoint(x: 21, y: 28))
                ctx.strokePath()
                ctx.setLineWidth(4.5)
                ctx.move(to: CGPoint(x: 36, y: 40))
                ctx.addQuadCurve(to: CGPoint(x: 45, y: 36), control: CGPoint(x: 45, y: 43))
                ctx.addQuadCurve(to: CGPoint(x: 36, y: 25), control: CGPoint(x: 45, y: 31))
                ctx.addLine(to: CGPoint(x: 46, y: 25))
                ctx.strokePath()
            }
        }
    }

    // MARK: Para SwiftUI (garaje)

    private static var previewCache: [String: CGImage] = [:]

    static func preview(for car: CarSpec) -> CGImage? {
        let key = "\(car.id)-\(car.body.r)-\(car.body.g)-\(car.body.b)"
        if let cached = previewCache[key] { return cached }
        let w: CGFloat = 70
        let size = CGSize(width: w, height: w * car.kind.length)
        let image = vehicleImage(size: size, body: car.body, accent: car.accent, kind: car.kind)
        if let image { previewCache[key] = image }
        return image
    }
}
