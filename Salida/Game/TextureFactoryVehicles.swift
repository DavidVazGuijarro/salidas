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
                mFit(ctx, "trànsit", center: CGPoint(x: W * 0.72, y: H * 0.14), maxWidth: W * 0.30, maxSize: H * 0.14, color: blue)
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

// MARK: - Señales de obras y de carril

extension TextureFactory {

    private static func sFit(_ ctx: CGContext, _ text: String, center: CGPoint, maxWidth: CGFloat, maxSize: CGFloat, color: CGColor) {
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

    private static func arrowUp(_ ctx: CGContext, cx: CGFloat, y0: CGFloat, y1: CGFloat, width: CGFloat, color: CGColor) {
        ctx.setFillColor(color)
        let head = width * 1.6
        ctx.fill(CGRect(x: cx - width / 2, y: y0, width: width, height: y1 - y0 - head))
        ctx.move(to: CGPoint(x: cx - width * 1.3, y: y1 - head))
        ctx.addLine(to: CGPoint(x: cx + width * 1.3, y: y1 - head))
        ctx.addLine(to: CGPoint(x: cx, y: y1))
        ctx.closePath()
        ctx.fillPath()
    }

    /// Señales de obras: 13 peligro obras (triángulo), 14/15 carril cerrado a izquierda/derecha,
    /// 16/17 carril abierto a izquierda/derecha, 18 fin de obras.
    static func roadSignImage(kind: Int) -> CGImage? {
        let blue = CGColor(red: 0.0, green: 0.30, blue: 0.62, alpha: 1)
        let white = CGColor(gray: 0.97, alpha: 1)
        let red = CGColor(red: 0.85, green: 0.10, blue: 0.10, alpha: 1)
        if kind == 13 {
            return render(size: CGSize(width: 160, height: 140), scale: 2) { ctx in
                func tri(_ inset: CGFloat) {
                    ctx.move(to: CGPoint(x: 80, y: 136 - inset))
                    ctx.addLine(to: CGPoint(x: 6 + inset * 1.7, y: 6 + inset * 0.6))
                    ctx.addLine(to: CGPoint(x: 154 - inset * 1.7, y: 6 + inset * 0.6))
                    ctx.closePath()
                }
                ctx.setLineJoin(.round)
                tri(0); ctx.setFillColor(red); ctx.fillPath()
                tri(14); ctx.setFillColor(white); ctx.fillPath()
                // Obrero con pala sobre un montón de tierra
                let black = CGColor(gray: 0.08, alpha: 1)
                ctx.setFillColor(black)
                ctx.move(to: CGPoint(x: 42, y: 26))
                ctx.addLine(to: CGPoint(x: 78, y: 54))
                ctx.addLine(to: CGPoint(x: 118, y: 26))
                ctx.closePath()
                ctx.fillPath()
                ctx.fillEllipse(in: CGRect(x: 86, y: 78, width: 14, height: 14))
                ctx.setStrokeColor(black)
                ctx.setLineWidth(7)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: 90, y: 76)); ctx.addLine(to: CGPoint(x: 86, y: 52)); ctx.strokePath()
                ctx.move(to: CGPoint(x: 88, y: 70)); ctx.addLine(to: CGPoint(x: 66, y: 56)); ctx.strokePath()
                ctx.setLineWidth(4)
                ctx.move(to: CGPoint(x: 66, y: 56)); ctx.addLine(to: CGPoint(x: 52, y: 38)); ctx.strokePath()
                ctx.move(to: CGPoint(x: 92, y: 70)); ctx.addLine(to: CGPoint(x: 110, y: 62)); ctx.strokePath()
            }
        }
        return render(size: CGSize(width: 128, height: 180), scale: 2) { ctx in
            ctx.setFillColor(white)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 128, height: 180), cornerWidth: 12, cornerHeight: 12, transform: nil))
            ctx.fillPath()
            ctx.setFillColor(blue)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 5, y: 5, width: 118, height: 170), cornerWidth: 9, cornerHeight: 9, transform: nil))
            ctx.fillPath()
            if kind == 18 {
                sFit(ctx, "FIN", center: CGPoint(x: 64, y: 118), maxWidth: 92, maxSize: 44, color: white)
                sFit(ctx, "DE", center: CGPoint(x: 64, y: 84), maxWidth: 60, maxSize: 34, color: white)
                sFit(ctx, "OBRAS", center: CGPoint(x: 64, y: 48), maxWidth: 100, maxSize: 34, color: white)
                return
            }
            // Tres carriles: el cerrado (izquierda o derecha) con una aspa roja si está cerrado.
            let closedLeft = kind == 14 || kind == 16
            let isClosed = kind == 14 || kind == 15
            let xs: [CGFloat] = [28, 64, 100]
            let closedIdx = closedLeft ? 0 : 2
            // Líneas del borde de la calzada
            ctx.setFillColor(white)
            ctx.fill(CGRect(x: 8, y: 30, width: 4, height: 120))
            ctx.fill(CGRect(x: 116, y: 30, width: 4, height: 120))
            for (i, cx) in xs.enumerated() {
                if i == closedIdx && isClosed {
                    ctx.setStrokeColor(red)
                    ctx.setLineWidth(10)
                    ctx.setLineCap(.round)
                    ctx.move(to: CGPoint(x: cx - 14, y: 96)); ctx.addLine(to: CGPoint(x: cx + 14, y: 136)); ctx.strokePath()
                    ctx.move(to: CGPoint(x: cx + 14, y: 96)); ctx.addLine(to: CGPoint(x: cx - 14, y: 136)); ctx.strokePath()
                    // El tráfico del carril cerrado se desvía al contiguo
                    arrowUp(ctx, cx: cx, y0: 40, y1: 82, width: 7, color: white)
                } else {
                    arrowUp(ctx, cx: cx, y0: 40, y1: 150, width: 8, color: white)
                }
            }
            // Separadores discontinuos entre carriles
            ctx.setFillColor(white)
            for sx in [46, 82] as [CGFloat] {
                var y: CGFloat = 34
                while y < 146 {
                    ctx.fill(CGRect(x: sx - 1.5, y: y, width: 3, height: 10))
                    y += 18
                }
            }
            if !isClosed {
                sFit(ctx, "ABIERTO", center: CGPoint(x: 64, y: 16), maxWidth: 96, maxSize: 14, color: white)
            }
        }
    }
}

extension TextureFactory {
    /// Línea blanca continua (borde de calzada junto al arcén).
    static func solidLineImage() -> CGImage? {
        render(size: CGSize(width: 8, height: 32), scale: 1) { ctx in
            ctx.setFillColor(CGColor(gray: 0.97, alpha: 0.95))
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 32))
        }
    }

    /// Línea blanca discontinua (3 m de trazo y 3 m de hueco): el arcén abierto como carril.
    static func dashLineImage() -> CGImage? {
        render(size: CGSize(width: 8, height: 192), scale: 1) { ctx in
            ctx.setFillColor(CGColor(gray: 0.97, alpha: 0.92))
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 96))
        }
    }
}

extension TextureFactory {
    /// Abolladura y arañazos sobre la carrocería (fondo transparente).
    static func dentImage(seed: Int) -> CGImage? {
        render(size: CGSize(width: 128, height: 128), scale: 2) { ctx in
            var g = SplitMix64(seed: UInt64(seed &* 7919 &+ 13))
            func rnd() -> CGFloat { CGFloat(Double.random(in: 0..<1, using: &g)) }
            let space = CGColorSpaceCreateDeviceRGB()
            // Zona hundida: sombra oscura con borde claro
            let center = CGPoint(x: 64 + (rnd() - 0.5) * 16, y: 64 + (rnd() - 0.5) * 16)
            let colors = [CGColor(gray: 0, alpha: 0.62), CGColor(gray: 0, alpha: 0.30), CGColor(gray: 0, alpha: 0)] as CFArray
            if let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: 46, options: [])
            }
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.45))
            ctx.setLineWidth(2.2)
            ctx.addArc(center: CGPoint(x: center.x - 4, y: center.y + 4), radius: 30, startAngle: 0.5, endAngle: 2.4, clockwise: false)
            ctx.strokePath()
            // Pintura raspada y arañazos
            ctx.setLineCap(.round)
            for _ in 0..<7 {
                let a = rnd() * .pi * 2
                let r0 = 8 + rnd() * 22
                let len = 12 + rnd() * 28
                let p0 = CGPoint(x: center.x + cos(a) * r0, y: center.y + sin(a) * r0)
                let p1 = CGPoint(x: p0.x + cos(a + 0.8) * len, y: p0.y + sin(a + 0.8) * len)
                ctx.setStrokeColor(rnd() < 0.5 ? CGColor(gray: 0.65, alpha: 0.85) : CGColor(red: 0.30, green: 0.12, blue: 0.08, alpha: 0.8))
                ctx.setLineWidth(1 + rnd() * 1.4)
                ctx.move(to: p0)
                ctx.addLine(to: p1)
                ctx.strokePath()
            }
        }
    }
}
