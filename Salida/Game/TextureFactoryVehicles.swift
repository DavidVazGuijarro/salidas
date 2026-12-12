import SpriteKit
import CoreGraphics
import CoreText

/// Detalles de vehículo pintados por código: llantas, pasos de rueda, delanteras, traseras con matrícula y costados.
extension TextureFactory {

    private static func vText(_ ctx: CGContext, _ text: String, center: CGPoint, size: CGFloat, color: CGColor) {
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color]
        let str = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary)!
        let line = CTLineCreateWithAttributedString(str)
        var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
        let w = CGFloat(CTLineGetTypographicBounds(line, &asc, &desc, &lead))
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: center.x - w / 2, y: center.y - (asc - desc) / 2)
        CTLineDraw(line, ctx)
    }

    private static func roundedRect(_ ctx: CGContext, _ r: CGRect, _ radius: CGFloat, fill: CGColor) {
        ctx.setFillColor(fill)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.fillPath()
    }

    /// Matrícula española: fondo blanco, banda azul europea y cuatro números con tres letras.
    private static func plate(_ ctx: CGContext, _ r: CGRect, seed: Int) {
        roundedRect(ctx, r, r.height * 0.12, fill: CGColor(gray: 0.12, alpha: 1))
        let inner = r.insetBy(dx: r.height * 0.05, dy: r.height * 0.05)
        roundedRect(ctx, inner, r.height * 0.1, fill: CGColor(gray: 0.96, alpha: 1))
        let band = CGRect(x: inner.minX, y: inner.minY, width: inner.width * 0.11, height: inner.height)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.25, blue: 0.70, alpha: 1))
        ctx.fill(band)
        let letters = Array("BCDFGHJKLMNPRSTVWXYZ")
        let digits = String(format: "%04d", (seed * 7919 + 1234) % 10000)
        let l1 = letters[(seed * 3 + 1) % letters.count], l2 = letters[(seed * 5 + 4) % letters.count], l3 = letters[(seed * 7 + 9) % letters.count]
        vText(ctx, "\(digits) \(l1)\(l2)\(l3)", center: CGPoint(x: inner.minX + inner.width * 0.57, y: inner.midY),
              size: inner.height * 0.62, color: CGColor(gray: 0.08, alpha: 1))
    }

    /// Llanta de aleación de cinco radios dobles.
    static func wheelImage() -> CGImage? {
        render(size: CGSize(width: 128, height: 128), scale: 2) { ctx in
            let c = CGPoint(x: 64, y: 64)
            ctx.setFillColor(CGColor(gray: 0.10, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 2, y: 2, width: 124, height: 124))
            ctx.setFillColor(CGColor(gray: 0.80, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 6, y: 6, width: 116, height: 116))
            ctx.setFillColor(CGColor(gray: 0.12, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 14, y: 14, width: 100, height: 100))
            // Radios
            ctx.setFillColor(CGColor(gray: 0.76, alpha: 1))
            for k in 0..<5 {
                for off in [-7.0, 7.0] as [CGFloat] {
                    ctx.saveGState()
                    ctx.translateBy(x: c.x, y: c.y)
                    ctx.rotate(by: CGFloat(k) * 2 * .pi / 5 + off * .pi / 180)
                    ctx.fill(CGRect(x: 14, y: -4.5, width: 42, height: 9))
                    ctx.restoreGState()
                }
            }
            ctx.setFillColor(CGColor(gray: 0.84, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 44, y: 44, width: 40, height: 40))
            ctx.setFillColor(CGColor(gray: 0.30, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 54, y: 54, width: 20, height: 20))
            ctx.setFillColor(CGColor(gray: 0.1, alpha: 1))
            for k in 0..<5 {
                let a = CGFloat(k) * 2 * .pi / 5
                ctx.fillEllipse(in: CGRect(x: 64 + cos(a) * 14 - 2.5, y: 64 + sin(a) * 14 - 2.5, width: 5, height: 5))
            }
        }
    }

    /// Sombra oscura del paso de rueda (círculo con borde suave).
    static func archImage() -> CGImage? {
        render(size: CGSize(width: 64, height: 64), scale: 2) { ctx in
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [CGColor(gray: 0.02, alpha: 1), CGColor(gray: 0.02, alpha: 0.95), CGColor(gray: 0.02, alpha: 0)] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.8, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                       endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
            }
        }
    }

    /// Trasera de coche o furgoneta: pilotos con carcasa, matrícula, anagrama y escapes.
    static func carRearImage(style: Int, seed: Int) -> CGImage? {
        render(size: CGSize(width: 320, height: 113), scale: 2) { ctx in
            let W: CGFloat = 320, H: CGFloat = 113
            // Carcasas de los pilotos
            for side in [0, 1] {
                let x = side == 0 ? W * 0.03 : W * 0.70
                roundedRect(ctx, CGRect(x: x, y: H * 0.44, width: W * 0.27, height: H * 0.34), 6, fill: CGColor(gray: 0.06, alpha: 1))
                roundedRect(ctx, CGRect(x: x + 4, y: H * 0.49, width: W * 0.27 - 8, height: H * 0.24), 4,
                            fill: CGColor(red: 0.45, green: 0.04, blue: 0.05, alpha: 1))
                roundedRect(ctx, CGRect(x: x + W * 0.17, y: H * 0.51, width: W * 0.08, height: H * 0.20), 3,
                            fill: CGColor(red: 0.95, green: 0.55, blue: 0.10, alpha: 1))
            }
            plate(ctx, CGRect(x: W * 0.36, y: H * 0.18, width: W * 0.28, height: H * 0.19), seed: seed)
            // Anagrama genérico
            ctx.setFillColor(CGColor(gray: 0.75, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: W * 0.5 - 7, y: H * 0.58, width: 14, height: 14))
            ctx.setFillColor(CGColor(gray: 0.25, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: W * 0.5 - 4, y: H * 0.58 + 3, width: 8, height: 8))
            // Reflectores y escapes
            for x in [W * 0.07, W * 0.93 - 18] as [CGFloat] {
                roundedRect(ctx, CGRect(x: x, y: H * 0.06, width: 18, height: 7), 2, fill: CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1))
            }
            let tips = style == 4 ? [W * 0.14, W * 0.86] : [W * 0.82]
            for x in tips {
                ctx.setFillColor(CGColor(gray: 0.15, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: x - 11, y: H * 0.02, width: 22, height: 14))
                ctx.setFillColor(CGColor(gray: 0.78, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: x - 9, y: H * 0.03, width: 18, height: 11))
                ctx.setFillColor(CGColor(gray: 0.05, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: x - 6, y: H * 0.05, width: 12, height: 7))
            }
        }
    }

    /// Delantera: parrilla con lamas, carcasas de los faros, tomas de aire y matrícula.
    static func carFrontImage(style: Int, seed: Int) -> CGImage? {
        render(size: CGSize(width: 320, height: 113), scale: 2) { ctx in
            let W: CGFloat = 320, H: CGFloat = 113
            for side in [0, 1] {
                let x = side == 0 ? W * 0.03 : W * 0.70
                roundedRect(ctx, CGRect(x: x, y: H * 0.46, width: W * 0.27, height: H * 0.34), 8, fill: CGColor(gray: 0.08, alpha: 1))
                roundedRect(ctx, CGRect(x: x + 4, y: H * 0.52, width: W * 0.27 - 8, height: H * 0.22), 6, fill: CGColor(gray: 0.72, alpha: 1))
                ctx.setFillColor(CGColor(gray: 0.95, alpha: 1))
                ctx.fill(CGRect(x: x + 8, y: H * 0.58, width: W * 0.27 - 16, height: 5))
            }
            // Parrilla
            roundedRect(ctx, CGRect(x: W * 0.32, y: H * 0.48, width: W * 0.36, height: H * 0.28), 5, fill: CGColor(gray: 0.05, alpha: 1))
            ctx.setFillColor(CGColor(gray: 0.38, alpha: 1))
            for k in 0..<4 {
                ctx.fill(CGRect(x: W * 0.33, y: H * 0.51 + CGFloat(k) * H * 0.065, width: W * 0.34, height: 2.5))
            }
            ctx.setFillColor(CGColor(gray: 0.75, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: W * 0.5 - 6, y: H * 0.60, width: 12, height: 12))
            // Toma de aire inferior y antinieblas
            roundedRect(ctx, CGRect(x: W * 0.22, y: H * 0.06, width: W * 0.56, height: H * 0.14), 5, fill: CGColor(gray: 0.04, alpha: 1))
            for x in [W * 0.10, W * 0.90 - 22] as [CGFloat] {
                roundedRect(ctx, CGRect(x: x, y: H * 0.10, width: 22, height: 10), 4, fill: CGColor(gray: 0.85, alpha: 1))
            }
            plate(ctx, CGRect(x: W * 0.36, y: H * 0.24, width: W * 0.28, height: H * 0.19), seed: seed + 3)
        }
    }

    /// Costado de coche (0) o de furgoneta (1): faldón, líneas de puertas, tiradores, cromados y tapa del depósito.
    static func carSideImage(van: Bool, aspect: CGFloat) -> CGImage? {
        let W: CGFloat = 512
        let H = max(60, W / max(0.5, aspect))
        return render(size: CGSize(width: W, height: H), scale: 2) { ctx in
            let seam = CGColor(gray: 0.04, alpha: 0.55)
            ctx.setStrokeColor(seam)
            ctx.setLineWidth(2)
            func line(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
                ctx.move(to: CGPoint(x: x0 * W, y: y0 * H))
                ctx.addLine(to: CGPoint(x: x1 * W, y: y1 * H))
                ctx.strokePath()
            }
            if !van {
                ctx.setFillColor(CGColor(gray: 0.06, alpha: 0.85))
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.13))
                ctx.setFillColor(CGColor(gray: 0.82, alpha: 0.8))
                ctx.fill(CGRect(x: W * 0.14, y: H * 0.86, width: W * 0.70, height: 2.5))
                line(0.31, 0.14, 0.30, 0.90)
                line(0.52, 0.14, 0.52, 0.90)
                line(0.72, 0.14, 0.73, 0.88)
                line(0.30, 0.90, 0.72, 0.90)
                for u in [0.44, 0.64] as [CGFloat] {
                    roundedRect(ctx, CGRect(x: W * u, y: H * 0.64, width: W * 0.045, height: H * 0.06), 2, fill: CGColor(gray: 0.08, alpha: 0.9))
                }
                ctx.setStrokeColor(CGColor(gray: 0.08, alpha: 0.6))
                ctx.strokeEllipse(in: CGRect(x: W * 0.84, y: H * 0.52, width: H * 0.14, height: H * 0.14))
            } else {
                ctx.setFillColor(CGColor(gray: 0.22, alpha: 0.9))
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.15))
                // Puerta delantera, puerta corredera y portón
                line(0.76, 0.16, 0.76, 0.86)
                line(0.97, 0.16, 0.97, 0.80)
                line(0.36, 0.16, 0.36, 0.90)
                line(0.74, 0.16, 0.74, 0.90)
                line(0.36, 0.90, 0.74, 0.90)
                line(0.36, 0.16, 0.74, 0.16)
                roundedRect(ctx, CGRect(x: W * 0.79, y: H * 0.50, width: W * 0.05, height: H * 0.03), 2, fill: CGColor(gray: 0.08, alpha: 0.9))
                roundedRect(ctx, CGRect(x: W * 0.62, y: H * 0.50, width: W * 0.05, height: H * 0.03), 2, fill: CGColor(gray: 0.08, alpha: 0.9))
                ctx.setFillColor(CGColor(gray: 0.70, alpha: 0.7))
                ctx.fill(CGRect(x: W * 0.02, y: H * 0.34, width: W * 0.30, height: 2))
            }
        }
    }
}

// MARK: - Motos de los Mossos, chaleco del agente y línea de obras

extension TextureFactory {

    private static func mFit(_ ctx: CGContext, _ text: String, center: CGPoint, maxWidth: CGFloat, maxSize: CGFloat, color: CGColor) {
        func line(_ size: CGFloat) -> CTLine {
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
            let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color]
            let str = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary)!
            return CTLineCreateWithAttributedString(str)
        }
        var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
        let w100 = CGFloat(CTLineGetTypographicBounds(line(100), &asc, &desc, &lead))
        let size = min(maxSize, 100 * maxWidth / max(1, w100))
        let l = line(size)
        let w = CGFloat(CTLineGetTypographicBounds(l, &asc, &desc, &lead))
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: center.x - w / 2, y: center.y - (asc - desc) / 2)
        CTLineDraw(l, ctx)
    }

    private static func mChecker(_ ctx: CGContext, x0: CGFloat, x1: CGFloat, y: CGFloat, h: CGFloat, cell: CGFloat) {
        var x = x0
        var i = 0
        while x < x1 {
            let xr = min(x1, x + cell)
            ctx.setFillColor(i % 2 == 0 ? CGColor(red: 0.82, green: 0.10, blue: 0.12, alpha: 1) : CGColor(gray: 0.97, alpha: 1))
            ctx.fill(CGRect(x: x, y: y, width: xr - x, height: h))
            x += cell
            i += 1
        }
    }

    /// Costado de la moto de los Mossos (fondo transparente): "policia", distintivo 112 y "mossos d'esquadra".
    /// Variante 4: moto amarilla de Trànsit; variante 5: moto blanca de Seguretat Ciutadana.
    static func motoSideImage(variant: Int, aspect: CGFloat) -> CGImage? {
        let W: CGFloat = 512
        let H = max(64, W / max(0.3, aspect))
        return render(size: CGSize(width: W, height: H), scale: 2) { ctx in
            let blue = CGColor(red: 0.07, green: 0.16, blue: 0.52, alpha: 1)
            let white = CGColor(gray: 0.97, alpha: 1)
            // Carenado delantero: "policia" y distintivo
            mFit(ctx, "policia", center: CGPoint(x: W * 0.20, y: H * 0.68), maxWidth: W * 0.30, maxSize: H * 0.24, color: blue)
            let rd = CGRect(x: W * 0.05, y: H * 0.20, width: H * 0.22, height: H * 0.22)
            ctx.setFillColor(white)
            ctx.fillEllipse(in: rd)
            ctx.setStrokeColor(blue)
            ctx.setLineWidth(H * 0.015)
            ctx.strokeEllipse(in: rd)
            mFit(ctx, "112", center: CGPoint(x: rd.midX, y: rd.midY), maxWidth: rd.width * 0.7, maxSize: rd.height * 0.4,
                 color: CGColor(gray: 0.1, alpha: 1))
            mChecker(ctx, x0: W * 0.02, x1: W * 0.36, y: H * 0.02, h: H * 0.10, cell: W * 0.025)
            // Panel lateral bajo el asiento: "mossos d'esquadra" en dos líneas
            mFit(ctx, "mossos", center: CGPoint(x: W * 0.72, y: H * 0.56), maxWidth: W * 0.34, maxSize: H * 0.22, color: blue)
            mFit(ctx, "d'esquadra", center: CGPoint(x: W * 0.72, y: H * 0.32), maxWidth: W * 0.40, maxSize: H * 0.20, color: blue)
            if variant == 4 {
                // Trànsit: franja azul bajo el panel
                ctx.setFillColor(blue)
                ctx.fill(CGRect(x: W * 0.46, y: H * 0.08, width: W * 0.50, height: H * 0.07))
            }
        }
    }

    /// Espalda del chaleco del agente: azul marino con hombreras rojas, "POLICIA" y "mossos d'esquadra".
    static func motoVestImage() -> CGImage? {
        render(size: CGSize(width: 256, height: 232), scale: 2) { ctx in
            let navy = CGColor(red: 0.07, green: 0.10, blue: 0.22, alpha: 1)
            let red = CGColor(red: 0.82, green: 0.10, blue: 0.12, alpha: 1)
            ctx.setFillColor(navy)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 8, y: 4, width: 240, height: 224), cornerWidth: 26, cornerHeight: 26, transform: nil))
            ctx.fillPath()
            ctx.setFillColor(red)
            ctx.fill(CGRect(x: 26, y: 190, width: 54, height: 36))
            ctx.fill(CGRect(x: 176, y: 190, width: 54, height: 36))
            mFit(ctx, "POLICIA", center: CGPoint(x: 128, y: 138), maxWidth: 190, maxSize: 52, color: CGColor(gray: 0.97, alpha: 1))
            mFit(ctx, "mossos d'esquadra", center: CGPoint(x: 128, y: 98), maxWidth: 190, maxSize: 24, color: CGColor(gray: 0.97, alpha: 1))
            mChecker(ctx, x0: 54, x1: 202, y: 66, h: 12, cell: 12)
        }
    }

    /// Línea continua amarilla provisional de las obras.
    static func workLineImage() -> CGImage? {
        render(size: CGSize(width: 8, height: 32), scale: 1) { ctx in
            ctx.setFillColor(CGColor(red: 0.98, green: 0.80, blue: 0.10, alpha: 0.96))
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 32))
        }
    }
}
