import SwiftUI
import Foundation
import UIKit

final class WatchfaceAIEngine: ObservableObject {
    static let recommendedModels = ["gemini-3.5-flash-lite", "gemini-3.5-flash", "gemini-flash-latest"]

    @Published var isGenerating: Bool = false
    @Published var statusMessage: String = ""
    @Published var activeModelName: String = "gemini-3.5-flash-lite"
    @Published var coachSummary: String = "Günlük aktivitenizi analiz etmek için 'AI Koç Özeti Al' butonuna dokunun."
    @Published var isCoachLoading: Bool = false

    // MARK: - Hybrid AI Generator (Offline-First + Optional Gemini BYOK Cloud)

    func generateDesign(
        prompt: String,
        currentResolution: WatchResolution,
        useCloudAI: Bool,
        apiKey: String,
        completion: @escaping (WatchfaceDesign) -> Void
    ) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusMessage = "Önce nasıl bir kadran istediğinizi yazın."
            return
        }

        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if useCloudAI && !cleanKey.isEmpty {
            generateWithGeminiCloud(prompt: trimmed, resolution: currentResolution, apiKey: cleanKey, completion: completion)
        } else {
            isGenerating = true
            statusMessage = "Yerel AI Motoru kadranı tasarlıyor..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self = self else { return }
                let design = self.generateOfflineDesign(prompt: trimmed, resolution: currentResolution)
                self.isGenerating = false
                self.statusMessage = "Yerel AI tasarımı uygulandı: \(design.title)"
                AppHaptics.success()
                completion(design)
            }
        }
    }

    func suggestForWeatherAndMood(weather: WeatherSnapshot?, resolution: WatchResolution) -> WatchfaceDesign {
        guard let w = weather else {
            return WatchfaceDesign.galleryPresets[0]
        }
        if w.temperatureC <= 8 || w.wearfitCode == 0x04 {
            return WatchfaceDesign(title: "Buzul Kış", subtitle: "\(w.temperatureC)°C • SOĞUK", pattern: .radarGrid, timePosition: .center, accentHex: "#38BDF8", secondaryHex: "#E0F2FE", backgroundHex: "#050B14", topComplication: .weather, bottomComplication: .steps, resolution: resolution)
        } else if w.wearfitCode == 0x03 || w.wearfitCode == 0x05 {
            return WatchfaceDesign(title: "Yağmur Nabzı", subtitle: "YAĞMURLU", pattern: .kineticWave, timePosition: .top, accentHex: "#A855F7", secondaryHex: "#F3E8FF", backgroundHex: "#080712", topComplication: .weather, bottomComplication: .battery, resolution: resolution)
        } else {
            return WatchfaceDesign(title: "Güneş Krono", subtitle: "\(w.temperatureC)°C • AÇIK", pattern: .crimsonGlow, timePosition: .center, accentHex: "#F59E0B", secondaryHex: "#FFFFFF", backgroundHex: "#0A0906", topComplication: .weather, bottomComplication: .steps, resolution: resolution)
        }
    }

    // MARK: - AI Health Coach (Zepp Coach Style — Offline + Gemini BYOK)

    func generateHealthCoachAdvice(
        steps: Int,
        goal: Int,
        heartRate: Int,
        readiness: Int,
        weather: WeatherSnapshot?,
        useCloudAI: Bool,
        apiKey: String
    ) {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if useCloudAI && !cleanKey.isEmpty {
            isCoachLoading = true
            let weatherText = weather != nil ? "\(weather!.temperatureC)°C \(weather!.descriptionTR)" : "bilinmiyor"
            let prompt = "Kısa, motive edici ve somut bir Türkçe fitness/sağlık özeti yaz (en fazla 2 cümle, tıbbi teşhis koyma). Veriler: Adım \(steps)/\(goal), Nabız \(heartRate) bpm, Enerji Skoru \(readiness)/100, Hava \(weatherText)."
            let payload: [String: Any] = [
                "contents": [["parts": [["text": prompt]]]],
                "generationConfig": ["temperature": 0.7, "maxOutputTokens": 180]
            ]
            guard let body = try? JSONSerialization.data(withJSONObject: payload),
                  let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(activeModelName):generateContent") else {
                isCoachLoading = false
                coachSummary = offlineCoachAdvice(steps: steps, goal: goal, heartRate: heartRate, readiness: readiness)
                return
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(cleanKey, forHTTPHeaderField: "x-goog-api-key")
            req.httpBody = body
            URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
                guard let self = self else { return }
                DispatchQueue.main.async {
                    self.isCoachLoading = false
                    if let data = data,
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let cands = json["candidates"] as? [[String: Any]],
                       let parts = (cands.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]] {
                        let text = parts.compactMap { $0["text"] as? String }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty {
                            self.coachSummary = text
                            AppHaptics.success()
                            return
                        }
                    }
                    self.coachSummary = self.offlineCoachAdvice(steps: steps, goal: goal, heartRate: heartRate, readiness: readiness)
                }
            }.resume()
        } else {
            coachSummary = offlineCoachAdvice(steps: steps, goal: goal, heartRate: heartRate, readiness: readiness)
            AppHaptics.light()
        }
    }

    private func offlineCoachAdvice(steps: Int, goal: Int, heartRate: Int, readiness: Int) -> String {
        let remain = max(0, goal - steps)
        if remain == 0 {
            return "Günlük \(goal) adım hedefini tamamladın! Enerji skorun \(readiness)/100 ve nabzın \(heartRate) bpm ile dengede; hafif esneme ile günü kapatabilirsin."
        } else if remain < 2500 {
            return "Hedefe sadece \(remain) adım kaldı (yaklaşık 18 dk tempolu yürüyüş). Enerji skorun \(readiness)/100; kısa bir GPS yürüyüşü başlatmak için ideal."
        } else {
            return "Şu an \(steps) adımdasın ve enerji skorun \(readiness)/100. Gün içinde 25–30 dakikalık orta tempolu bir yürüyüşle hedefe yaklaşabilirsin."
        }
    }

    // MARK: - Offline Semantic Design Engine

    func generateOfflineDesign(prompt: String, resolution: WatchResolution) -> WatchfaceDesign {
        let p = prompt.lowercased()
        var accent = "#E52521"
        var secondary = "#FFFFFF"
        var bg = "#08090D"
        var pattern: BackgroundPattern = .crimsonGlow
        var title = "AI Taktik Kadran"
        var subtitle = "ULTRA8MINI"

        if p.contains("mavi") || p.contains("buz") || p.contains("uzay") || p.contains("cyber") || p.contains("neon") {
            accent = "#38BDF8"; secondary = "#E0F2FE"; bg = "#060B14"
            pattern = p.contains("uzay") || p.contains("nebula") ? .nebula : .radarGrid
            title = "Cyber Buz Kadran"; subtitle = "CYBER • OS"
        } else if p.contains("yeşil") || p.contains("yesil") || p.contains("matrix") || p.contains("asker") {
            accent = "#22C55E"; secondary = "#DCFCE7"; bg = "#060D08"
            pattern = .radarGrid; title = "Taktik Radar"; subtitle = "TAC-OPS"
        } else if p.contains("altın") || p.contains("altin") || p.contains("lüks") || p.contains("gold") || p.contains("sarı") {
            accent = "#F59E0B"; secondary = "#FEF3C7"; bg = "#0B0906"
            pattern = .carbon; title = "Altın Kronograf"; subtitle = "CHRONO • GT"
        } else if p.contains("mor") || p.contains("galaksi") || p.contains("synth") {
            accent = "#A855F7"; secondary = "#F3E8FF"; bg = "#0A0712"
            pattern = .nebula; title = "Nebula Mor"; subtitle = "SYNTHWAVE"
        } else if p.contains("karbon") || p.contains("yarış") || p.contains("spor") {
            accent = "#E52521"; secondary = "#FFFFFF"; bg = "#0A0B0E"
            pattern = .carbon; title = "Karbon Yarış"; subtitle = "SPORT • PRO"
        } else if p.contains("sade") || p.contains("minimal") || p.contains("oled") {
            accent = "#E52521"; secondary = "#FFFFFF"; bg = "#000000"
            pattern = .pureOLED; title = "Minimal OLED"; subtitle = "PURE BLACK"
        }

        var pos: TimePosition = .center
        if p.contains("üst") || p.contains("ust") { pos = .top }
        else if p.contains("alt") || p.contains("aşağı") { pos = .bottom }

        return WatchfaceDesign(
            title: title,
            subtitle: subtitle,
            pattern: pattern,
            timePosition: pos,
            accentHex: accent,
            secondaryHex: secondary,
            backgroundHex: bg,
            showTicks: !p.contains("sade"),
            showStepsWidget: true,
            showBatteryRing: true,
            topComplication: .weather,
            bottomComplication: .steps,
            resolution: resolution,
            aiPromptUsed: prompt
        )
    }

    // MARK: - Gemini Cloud AI (BYOK + Auto-Fallback + 4G Retry)

    private func generateWithGeminiCloud(
        prompt: String,
        resolution: WatchResolution,
        apiKey: String,
        completion: @escaping (WatchfaceDesign) -> Void
    ) {
        isGenerating = true
        statusMessage = "Gemini AI kadran konseptini tasarlıyor..."

        let systemInstruction = """
        Sen profesyonel bir akıllı saat kadranı tasarımcısısın. SADECE geçerli bir JSON nesnesi döndür:
        {"title":"Kısa Türkçe ad","subtitle":"ÜST ETİKET","pattern":"Saf Siyah|Karbon|Kızıl Halka|Taktik Radar|Kinetik Dalga|Nebula","timePosition":"Üst|Orta|Alt","accentHex":"#E52521","secondaryHex":"#FFFFFF","backgroundHex":"#08090D","showTicks":true,"topComplication":"Hava|Batarya|Adım|Tarih|Nabız|Yok","bottomComplication":"Adım|Batarya|Hava|Tarih|Nabız|Yok"}
        Kullanıcı isteği: \(prompt)
        """

        let payload: [String: Any] = [
            "contents": [["parts": [["text": systemInstruction]]]],
            "generationConfig": ["temperature": 0.7, "maxOutputTokens": 400]
        ]

        guard let body = try? JSONSerialization.data(withJSONObject: payload) else {
            isGenerating = false
            completion(generateOfflineDesign(prompt: prompt, resolution: resolution))
            return
        }

        var models = [activeModelName]
        for m in Self.recommendedModels where !models.contains(m) { models.append(m) }

        runGeminiRequest(models: models, index: 0, retry: 0, apiKey: apiKey, body: body, originalPrompt: prompt, resolution: resolution, completion: completion)
    }

    private func runGeminiRequest(
        models: [String], index: Int, retry: Int, apiKey: String, body: Data,
        originalPrompt: String, resolution: WatchResolution, completion: @escaping (WatchfaceDesign) -> Void
    ) {
        let model = models[index]
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        req.httpBody = body

        let cfg = URLSessionConfiguration.ephemeral
        cfg.waitsForConnectivity = true
        cfg.timeoutIntervalForRequest = 25

        URLSession(configuration: cfg).dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            if let err = err as NSError? {
                if retry < 1 && (err.code == NSURLErrorNetworkConnectionLost || err.code == NSURLErrorTimedOut) {
                    DispatchQueue.global().asyncAfter(deadline: .now() + 0.9) {
                        self.runGeminiRequest(models: models, index: index, retry: retry + 1, apiKey: apiKey, body: body, originalPrompt: originalPrompt, resolution: resolution, completion: completion)
                    }
                    return
                }
                DispatchQueue.main.async {
                    self.isGenerating = false
                    self.statusMessage = "Bulut AI erişilemedi, Yerel AI ile üretildi."
                    completion(self.generateOfflineDesign(prompt: originalPrompt, resolution: resolution))
                }
                return
            }

            let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if statusCode != 200, index + 1 < models.count {
                self.runGeminiRequest(models: models, index: index + 1, retry: 0, apiKey: apiKey, body: body, originalPrompt: originalPrompt, resolution: resolution, completion: completion)
                return
            }

            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cands = json["candidates"] as? [[String: Any]],
                  let parts = (cands.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]] else {
                DispatchQueue.main.async {
                    self.isGenerating = false
                    self.statusMessage = "Gemini yanıtı çözülemedi, Yerel AI kullanıldı."
                    completion(self.generateOfflineDesign(prompt: originalPrompt, resolution: resolution))
                }
                return
            }

            let rawText = parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
            let parsed = self.parseGeminiDesignJSON(rawText, prompt: originalPrompt, resolution: resolution)

            DispatchQueue.main.async {
                self.isGenerating = false
                self.activeModelName = model
                self.statusMessage = "Gemini AI (\(model)) ile tasarlandı: \(parsed.title)"
                AppHaptics.success()
                completion(parsed)
            }
        }.resume()
    }

    private func parseGeminiDesignJSON(_ text: String, prompt: String, resolution: WatchResolution) -> WatchfaceDesign {
        let cleaned = text
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let startIdx = cleaned.firstIndex(of: "{"),
              let endIdx = cleaned.lastIndex(of: "}"),
              let jsonData = String(cleaned[startIdx...endIdx]).data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return generateOfflineDesign(prompt: prompt, resolution: resolution)
        }

        return WatchfaceDesign(
            title: (dict["title"] as? String) ?? "Gemini Kadran",
            subtitle: (dict["subtitle"] as? String) ?? "ULTRA8MINI",
            pattern: BackgroundPattern(rawValue: (dict["pattern"] as? String) ?? "") ?? .crimsonGlow,
            timePosition: TimePosition(rawValue: (dict["timePosition"] as? String) ?? "") ?? .center,
            accentHex: (dict["accentHex"] as? String) ?? "#E52521",
            secondaryHex: (dict["secondaryHex"] as? String) ?? "#FFFFFF",
            backgroundHex: (dict["backgroundHex"] as? String) ?? "#08090D",
            showTicks: (dict["showTicks"] as? Bool) ?? true,
            topComplication: WatchComplication(rawValue: (dict["topComplication"] as? String) ?? "") ?? .weather,
            bottomComplication: WatchComplication(rawValue: (dict["bottomComplication"] as? String) ?? "") ?? .steps,
            resolution: resolution,
            aiPromptUsed: prompt
        )
    }

    // MARK: - High-Res PNG Renderer & RGB565 .bin Dial Packer

    func renderWatchfaceImage(
        design: WatchfaceDesign,
        customPhoto: UIImage?,
        scaleMultiplier: CGFloat = 2.0,
        includeSampleTime: Bool = false,
        sampleWeatherText: String = "14°C",
        sampleStepsText: String = "4.280",
        sampleBatteryText: String = "84%",
        sampleHRText: String = "72 BPM"
    ) -> UIImage {
        let width = CGFloat(design.resolution.width) * scaleMultiplier
        let height = CGFloat(design.resolution.height) * scaleMultiplier
        let size = CGSize(width: width, height: height)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)

            UIColor(Color(hex: design.backgroundHex)).setFill()
            cg.fill(rect)

            let accentUI = UIColor(Color(hex: design.accentHex))
            let secondaryUI = UIColor(Color(hex: design.secondaryHex))

            if let photo = customPhoto {
                drawAspectFill(photo, in: rect)
                UIColor.black.withAlphaComponent(0.38).setFill()
                cg.fill(rect)
            } else {
                drawProceduralPattern(design.pattern, in: rect, accent: accentUI, context: cg)
            }

            if design.showTicks {
                let inset: CGFloat = 20.0 * scaleMultiplier
                let tickRect = rect.insetBy(dx: inset, dy: inset)
                let tickPath = UIBezierPath(roundedRect: tickRect, cornerRadius: 34.0 * scaleMultiplier)
                accentUI.withAlphaComponent(0.45).setStroke()
                tickPath.lineWidth = 2.0 * scaleMultiplier
                tickPath.stroke()
            }

            // Subtitle badge
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11.0 * scaleMultiplier, weight: .bold),
                .foregroundColor: accentUI.withAlphaComponent(0.92),
                .kern: 1.8 * scaleMultiplier
            ]
            let subStr = NSAttributedString(string: design.subtitle.uppercased(), attributes: labelAttrs)
            let subSize = subStr.size()
            let subY: CGFloat = design.timePosition == .top ? height * 0.84 : height * 0.11
            subStr.draw(at: CGPoint(x: (width - subSize.width) / 2.0, y: subY))

            // Complications (Top & Bottom Pills)
            drawComplicationPill(
                design.topComplication,
                yPos: height * 0.21,
                width: width,
                scale: scaleMultiplier,
                accent: accentUI,
                weather: sampleWeatherText,
                steps: sampleStepsText,
                battery: sampleBatteryText,
                hr: sampleHRText
            )
            drawComplicationPill(
                design.bottomComplication,
                yPos: height * 0.74,
                width: width,
                scale: scaleMultiplier,
                accent: accentUI,
                weather: sampleWeatherText,
                steps: sampleStepsText,
                battery: sampleBatteryText,
                hr: sampleHRText
            )

            if includeSampleTime {
                let timeAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: 54.0 * scaleMultiplier, weight: .heavy),
                    .foregroundColor: secondaryUI
                ]
                let timeStr = NSAttributedString(string: "04:40", attributes: timeAttrs)
                let tSize = timeStr.size()
                let tY: CGFloat
                switch design.timePosition {
                case .top: tY = height * 0.28
                case .center: tY = (height - tSize.height) / 2.0
                case .bottom: tY = height * 0.56
                }
                timeStr.draw(at: CGPoint(x: (width - tSize.width) / 2.0, y: tY))
            }
        }
    }

    private func drawComplicationPill(
        _ comp: WatchComplication, yPos: CGFloat, width: CGFloat, scale: CGFloat, accent: UIColor,
        weather: String, steps: String, battery: String, hr: String
    ) {
        guard comp != .none else { return }
        let text: String
        switch comp {
        case .none: return
        case .battery: text = "BAT \(battery)"
        case .steps: text = "ADIM \(steps)"
        case .weather: text = "HAVA \(weather)"
        case .date: text = "16 ARA • ÇAR"
        case .heartRate: text = "♥ \(hr)"
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 11.5 * scale, weight: .semibold),
            .foregroundColor: UIColor.white.withAlphaComponent(0.92)
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let s = str.size()
        let padX = 12.0 * scale
        let padY = 4.5 * scale
        let pillRect = CGRect(
            x: (width - (s.width + padX * 2)) / 2.0,
            y: yPos,
            width: s.width + padX * 2,
            height: s.height + padY * 2
        )
        let path = UIBezierPath(roundedRect: pillRect, cornerRadius: pillRect.height / 2.0)
        UIColor.white.withAlphaComponent(0.10).setFill()
        path.fill()
        accent.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 1.2 * scale
        path.stroke()
        str.draw(at: CGPoint(x: pillRect.minX + padX, y: pillRect.minY + padY))
    }

    func buildRGB565DialBinary(design: WatchfaceDesign, customPhoto: UIImage?) -> Data {
        let image = renderWatchfaceImage(design: design, customPhoto: customPhoto, scaleMultiplier: 1.0, includeSampleTime: false)
        let w = design.resolution.width
        let h = design.resolution.height
        guard let cgImage = image.cgImage else { return Data() }

        let bytesPerRow = 4 * w
        var rgba = [UInt8](repeating: 0, count: h * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let ctx = CGContext(data: &rgba, width: w, height: h, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: bitmapInfo) else {
            return Data()
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        var out = Data(capacity: 16 + w * h * 2)
        let posByte: UInt8 = design.timePosition == .top ? 0 : (design.timePosition == .center ? 1 : 2)
        let header: [UInt8] = [
            0x55, 0x38, 0x57, 0x46,
            UInt8((w >> 8) & 0xFF), UInt8(w & 0xFF),
            UInt8((h >> 8) & 0xFF), UInt8(h & 0xFF),
            0x01, posByte, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
        ]
        out.append(contentsOf: header)

        var pixelIndex = 0
        let totalPixels = w * h
        while pixelIndex < totalPixels {
            let base = pixelIndex * 4
            let r = UInt16(rgba[base]) >> 3
            let g = UInt16(rgba[base + 1]) >> 2
            let b = UInt16(rgba[base + 2]) >> 3
            let rgb565: UInt16 = (r << 11) | (g << 5) | b
            out.append(UInt8((rgb565 >> 8) & 0xFF))
            out.append(UInt8(rgb565 & 0xFF))
            pixelIndex += 1
        }
        return out
    }

    private func drawAspectFill(_ image: UIImage, in rect: CGRect) {
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else { return }
        let scale = max(rect.width / imgSize.width, rect.height / imgSize.height)
        let drawW = imgSize.width * scale
        let drawH = imgSize.height * scale
        let drawRect = CGRect(x: rect.midX - drawW / 2.0, y: rect.midY - drawH / 2.0, width: drawW, height: drawH)
        image.draw(in: drawRect)
    }

    private func drawProceduralPattern(_ pattern: BackgroundPattern, in rect: CGRect, accent: UIColor, context: CGContext) {
        let w = rect.width
        let h = rect.height
        let center = CGPoint(x: w / 2.0, y: h / 2.0)

        switch pattern {
        case .pureOLED:
            break
        case .carbon:
            let step: CGFloat = max(12.0, w / 22.0)
            var y: CGFloat = 0
            var row = 0
            while y < h {
                var x: CGFloat = (row % 2 == 0) ? 0 : step / 2.0
                while x < w {
                    UIColor.white.withAlphaComponent(0.06).setFill()
                    context.fill(CGRect(x: x, y: y, width: step * 0.45, height: step * 0.45))
                    x += step
                }
                y += step * 0.65
                row += 1
            }
        case .crimsonGlow:
            let colors = [accent.withAlphaComponent(0.42).cgColor, UIColor.clear.cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0]) {
                context.drawRadialGradient(grad, startCenter: center, startRadius: 10, endCenter: center, endRadius: max(w, h) * 0.52, options: [])
            }
        case .radarGrid:
            accent.withAlphaComponent(0.18).setStroke()
            context.setLineWidth(1.5)
            for r in [w * 0.18, w * 0.30, w * 0.42] {
                context.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }
            context.move(to: CGPoint(x: center.x, y: 0)); context.addLine(to: CGPoint(x: center.x, y: h))
            context.move(to: CGPoint(x: 0, y: center.y)); context.addLine(to: CGPoint(x: w, y: center.y))
            context.strokePath()
        case .kineticWave:
            accent.withAlphaComponent(0.28).setStroke()
            context.setLineWidth(2.5)
            for i in 0..<7 {
                let path = UIBezierPath()
                let yOffset = h * 0.25 + CGFloat(i) * (h * 0.08)
                path.move(to: CGPoint(x: 0, y: yOffset))
                path.addCurve(to: CGPoint(x: w, y: yOffset), controlPoint1: CGPoint(x: w * 0.33, y: yOffset - 36), controlPoint2: CGPoint(x: w * 0.66, y: yOffset + 36))
                path.stroke()
            }
        case .nebula:
            let c1 = CGPoint(x: w * 0.28, y: h * 0.30)
            let c2 = CGPoint(x: w * 0.75, y: h * 0.72)
            let g1Colors = [accent.withAlphaComponent(0.45).cgColor, UIColor.clear.cgColor] as CFArray
            let g2Colors = [UIColor.systemIndigo.withAlphaComponent(0.35).cgColor, UIColor.clear.cgColor] as CFArray
            if let g1 = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: g1Colors, locations: [0, 1]) {
                context.drawRadialGradient(g1, startCenter: c1, startRadius: 5, endCenter: c1, endRadius: w * 0.55, options: [])
            }
            if let g2 = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: g2Colors, locations: [0, 1]) {
                context.drawRadialGradient(g2, startCenter: c2, startRadius: 5, endCenter: c2, endRadius: w * 0.55, options: [])
            }
        }
    }
}
