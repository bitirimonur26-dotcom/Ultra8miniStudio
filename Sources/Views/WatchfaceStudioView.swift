import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct WatchfaceStudioView: View {
    @ObservedObject var ble: Ultra8BLEManager
    @ObservedObject var aiEngine: WatchfaceAIEngine
    @ObservedObject var weatherService: WeatherWorkoutService
    @Binding var savedState: SavedStudioState
    let onSaveState: () -> Void

    @State private var design: WatchfaceDesign = WatchfaceDesign.galleryPresets[0]
    @State private var aiPromptText: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var customPhotoImage: UIImage? = nil
    @State private var showAISettingsSheet: Bool = false
    @State private var showBinImporter: Bool = false
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false

    private let paletteHexes: [String] = [
        "#E52521", "#F59E0B", "#22C55E", "#38BDF8", "#A855F7", "#FFFFFF"
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerRow
                liveWatchPreview
                presetAndAIPanel
                layoutAndColorPanel
                uploadAndSyncPanel
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
        .onChange(of: selectedPhotoItem) { newItem in
            loadSelectedPhoto(newItem)
        }
        .sheet(isPresented: $showAISettingsSheet) {
            AISettingsSheetView(savedState: $savedState, onSave: onSaveState)
        }
        .fileImporter(
            isPresented: $showBinImporter,
            allowedContentTypes: [.data, .zip, .item],
            allowsMultipleSelection: false
        ) { result in
            handleImportedPackage(result)
        }
    }

    private var headerRow: some View {
        HStack {
            Text("Kadran")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(.white)
            Spacer()
            Button {
                AppHaptics.light()
                showAISettingsSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles").font(.system(size: 12, weight: .bold))
                    Text(savedState.useCloudAI && !savedState.geminiAPIKey.isEmpty ? "Gemini AI" : "Yerel AI")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(StudioTheme.surfaceGlass))
                .overlay(Capsule().stroke(StudioTheme.crimson.opacity(0.6), lineWidth: 1))
            }
            .buttonStyle(TactileButtonStyle())
        }
    }

    private var liveWatchPreview: some View {
        TimelineView(.periodic(from: Date(), by: 15.0)) { context in
            let timeStr = formattedLiveTime(context.date)
            let weatherStr = weatherService.currentWeather != nil ? "\(weatherService.currentWeather!.temperatureC)°C" : "--°C"
            let bgImage = aiEngine.renderWatchfaceImage(
                design: design,
                customPhoto: customPhotoImage,
                scaleMultiplier: 1.5,
                includeSampleTime: false,
                sampleWeatherText: weatherStr,
                sampleStepsText: "\(ble.stepCount)",
                sampleBatteryText: "\(ble.batteryLevel)%",
                sampleHRText: "\(ble.heartRateBPM) BPM"
            )

            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "#2D313B"), Color(hex: "#151820")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 170, height: 200)
                        .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1.5))
                        .shadow(color: Color(hex: design.accentHex).opacity(0.32), radius: 16, x: 0, y: 6)

                    ZStack {
                        Image(uiImage: bgImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 150, height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))

                        VStack {
                            if design.timePosition == .bottom || design.timePosition == .center { Spacer() }
                            Text(timeStr)
                                .font(.system(size: 38, weight: .heavy, design: .rounded))
                                .foregroundColor(Color(hex: design.secondaryHex))
                                .shadow(color: Color.black.opacity(0.65), radius: 4, x: 0, y: 2)
                            if design.timePosition == .top || design.timePosition == .center { Spacer() }
                        }
                        .padding(.vertical, 30)
                        .frame(width: 150, height: 180)
                    }
                }
                .overlay(alignment: .trailing) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color(hex: "#454A57"))
                        .frame(width: 6, height: 30)
                        .offset(x: 5, y: -22)
                }

                Text("\(design.title) • \(ble.isConnected ? "Saatle Senkron" : "Önizleme")")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(StudioTheme.textSecondary)
            }
        }
    }

    private var presetAndAIPanel: some View {
        StudioGlassCard(cornerRadius: 18, padding: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Tasarım & AI")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.badge.plus")
                            Text("Fotoğraf")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(StudioTheme.crimson)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(WatchfaceDesign.galleryPresets) { preset in
                            let selected = (customPhotoImage == nil && design.title == preset.title)
                            Button {
                                AppHaptics.light()
                                customPhotoImage = nil
                                design = preset
                            } label: {
                                HStack(spacing: 6) {
                                    Circle().fill(Color(hex: preset.accentHex)).frame(width: 10, height: 10)
                                    Text(preset.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(selected ? StudioTheme.crimsonSoft : Color.white.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? StudioTheme.crimson : StudioTheme.surfaceBorder, lineWidth: 1))
                            }
                            .buttonStyle(TactileButtonStyle())
                        }
                    }
                }

                HStack(spacing: 8) {
                    TextField("AI: siyah karbon kırmızı spor...", text: $aiPromptText)
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(StudioTheme.surfaceBorder, lineWidth: 1))

                    Button {
                        AppHaptics.medium()
                        customPhotoImage = nil
                        aiEngine.generateDesign(
                            prompt: aiPromptText,
                            currentResolution: design.resolution,
                            useCloudAI: savedState.useCloudAI,
                            apiKey: savedState.geminiAPIKey
                        ) { generated in
                            design = generated
                        }
                    } label: {
                        if aiEngine.isGenerating {
                            ProgressView().tint(.white).frame(width: 42, height: 36)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 42, height: 36)
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 11).fill(StudioTheme.crimson))
                    .buttonStyle(TactileButtonStyle())
                    .disabled(aiEngine.isGenerating)
                }
            }
        }
    }

    private var layoutAndColorPanel: some View {
        StudioGlassCard(cornerRadius: 18, padding: 14) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    ForEach(TimePosition.allCases) { pos in
                        let selected = design.timePosition == pos
                        Button {
                            AppHaptics.light()
                            design.timePosition = pos
                        } label: {
                            Text("Saat: \(pos.rawValue)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(selected ? StudioTheme.crimson.opacity(0.35) : Color.white.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? StudioTheme.crimson : StudioTheme.surfaceBorder, lineWidth: 1))
                        }
                        .buttonStyle(TactileButtonStyle())
                    }
                }

                HStack(spacing: 12) {
                    Text("Renk")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(StudioTheme.textSecondary)
                    Spacer()
                    ForEach(paletteHexes, id: \.self) { hex in
                        let isSelected = design.accentHex.uppercased() == hex.uppercased()
                        Button {
                            AppHaptics.light()
                            design.accentHex = hex
                        } label: {
                            ZStack {
                                Circle().fill(Color(hex: hex)).frame(width: 24, height: 24)
                                if isSelected {
                                    Circle().stroke(Color.white, lineWidth: 2).frame(width: 30, height: 30)
                                }
                            }
                        }
                        .buttonStyle(TactileButtonStyle())
                    }
                }
            }
        }
    }

    private var uploadAndSyncPanel: some View {
        VStack(spacing: 10) {
            if ble.isTransferring {
                StudioGlassCard(cornerRadius: 16, padding: 14) {
                    VStack(spacing: 8) {
                        HStack {
                            Text(ble.transferStatusText)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Spacer()
                            Button("İptal") { ble.cancelTransfer() }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(StudioTheme.crimson)
                        }
                        ProgressView(value: max(0.0, min(1.0, ble.transferProgress)))
                            .tint(StudioTheme.crimson)
                    }
                }
            }

            // Primary: Direct nRF5 DFU (.zip / .bin) Watchface Upload
            Button {
                AppHaptics.medium()
                showBinImporter = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "applewatch.radiowaves.left.and.right")
                        .font(.system(size: 16, weight: .bold))
                    Text("Dışarıdan .zip / .bin Kadran Yükle (FE59)")
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [StudioTheme.crimson, Color(hex: "#B91C1C")], startPoint: .leading, endPoint: .trailing))
                )
            }
            .buttonStyle(TactileButtonStyle())
            .disabled(ble.isTransferring)

            // Secondary: Save custom PNG to Photos + Sync Watch Time & Weather
            Button {
                saveToPhotosAndSyncWatch()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                    Text("Tasarımı Fotoğraflara Kaydet & Saati Eşitle")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 14).fill(StudioTheme.surfaceGlass))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(StudioTheme.surfaceBorder, lineWidth: 1))
            }
            .buttonStyle(TactileButtonStyle())

            if let msg = feedbackMessage {
                Text(msg)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(feedbackIsError ? StudioTheme.amber : StudioTheme.emerald)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            } else if !ble.transferStatusText.isEmpty && !ble.isTransferring {
                Text(ble.transferStatusText)
                    .font(.system(size: 11.5))
                    .foregroundColor(StudioTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func formattedLiveTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    private func loadSelectedPhoto(_ item: PhotosPickerItem?) {
        guard let item = item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let img = UIImage(data: data) {
                await MainActor.run {
                    customPhotoImage = img
                    design.title = "Galeri Kadranı"
                    AppHaptics.success()
                }
            }
        }
    }

    private func saveToPhotosAndSyncWatch() {
        let image = aiEngine.renderWatchfaceImage(design: design, customPhoto: customPhotoImage, scaleMultiplier: 2.0, includeSampleTime: false)
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        if ble.isConnected {
            ble.syncCurrentTime()
            if let w = weatherService.currentWeather { ble.pushWeatherToWatch(w) }
        }
        var copy = design
        copy.id = UUID()
        savedState.savedDesigns.insert(copy, at: 0)
        if savedState.savedDesigns.count > 15 { savedState.savedDesigns.removeLast() }
        onSaveState()
        feedbackIsError = false
        feedbackMessage = "480×560 tasarım Fotoğraflar'a kaydedildi ve saat eşitlendi."
        AppHaptics.success()
    }

    private func handleImportedPackage(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            guard let rawData = try? Data(contentsOf: url), !rawData.isEmpty else {
                feedbackIsError = true
                feedbackMessage = "Dosya okunamadı."
                AppHaptics.error()
                return
            }
            let parsed = NRF5PackageHelper.parsePackage(data: rawData, fileName: url.lastPathComponent)
            feedbackMessage = nil
            ble.uploadWatchfacePackage(parsed)
        case .failure:
            break
        }
    }
}

struct AISettingsSheetView: View {
    @Binding var savedState: SavedStudioState
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.bgPrimary.ignoresSafeArea()
                Form {
                    Section {
                        Toggle("Gemini Bulut AI Kullan (BYOK)", isOn: $savedState.useCloudAI)
                            .tint(StudioTheme.crimson)
                        SecureField("Google AI Studio API Anahtarı", text: $savedState.geminiAPIKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("AI Motoru Ayarları")
                    } footer: {
                        Text("Anahtar girmezseniz Yerel (Offline) AI Motoru ücretsiz ve anında çalışır. Bulut AI için anahtarınız yalnızca bu iPhone'da saklanır (Model: gemini-3.5-flash-lite).")
                    }
                    .listRowBackground(StudioTheme.bgSecondary)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("AI Motoru")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kaydet") {
                        onSave()
                        AppHaptics.success()
                        dismiss()
                    }
                    .foregroundColor(StudioTheme.crimson)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
