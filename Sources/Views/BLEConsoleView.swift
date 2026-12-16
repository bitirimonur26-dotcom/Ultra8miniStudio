import SwiftUI

struct BLEConsoleView: View {
    @ObservedObject var ble: Ultra8BLEManager
    @State private var customHexInput: String = "AB0003FF7180"

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                headerTitle
                rssiTelemetryCard
                activeServicesRow
                quickCommandsGrid
                customHexBar
                packetLogCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 105)
        }
    }

    private var headerTitle: some View {
        HStack(spacing: 8) {
            Image(systemName: "antenna.radiowaves.left.and.right")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
            Text("BLE & OTA")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)
            Spacer()
        }
    }

    private var rssiTelemetryCard: some View {
        StudioGlassCard(cornerRadius: 20, padding: 16) {
            VStack(spacing: 12) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<10, id: \.self) { idx in
                        let barHeight = CGFloat(14 + idx * 5)
                        let activeThreshold = signalBarsCount
                        let isLit = idx < activeThreshold
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(isLit ? StudioTheme.crimson : Color.white.opacity(0.14))
                            .frame(width: 9, height: barHeight)
                    }
                }
                .frame(height: 64)

                Text("RSSI \(ble.rssi) dBm")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text(ble.isConnected ? "Bağlantı Gücü: \(signalQualityLabel) • Ultra8mini" : "Bağlantı Yok — Cihaz sekmesinden bağlanın")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(StudioTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var signalBarsCount: Int {
        if !ble.isConnected { return 1 }
        if ble.rssi >= -55 { return 9 }
        if ble.rssi >= -65 { return 7 }
        if ble.rssi >= -75 { return 5 }
        return 3
    }

    private var signalQualityLabel: String {
        if ble.rssi >= -60 { return "Güçlü" }
        if ble.rssi >= -75 { return "Orta" }
        return "Zayıf"
    }

    private var activeServicesRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Aktif Servisler")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)

            HStack(spacing: 10) {
                serviceBadge(code: "6E400001", label: "UART", active: ble.uartReady)
                serviceBadge(code: "FE59", label: "DFU / OTA", active: ble.dfuReady)
            }
        }
    }

    private func serviceBadge(code: String, label: String, active: Bool) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(active ? StudioTheme.emerald : StudioTheme.crimson)
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(code)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundColor(StudioTheme.textSecondary)
            }
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StudioTheme.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StudioTheme.surfaceBorder, lineWidth: 1))
    }

    private var quickCommandsGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: cols, spacing: 10) {
            consoleActionButton(icon: "paperplane", title: "Ping Gönder") {
                ble.requestBatteryAndPing()
            }
            consoleActionButton(icon: "waveform.path.ecg", title: "OTA Kontrol") {
                ble.checkOTAStatus()
            }
            consoleActionButton(icon: "bell.badge", title: "Titret (0x71)") {
                ble.findWatch()
            }
            consoleActionButton(icon: "trash", title: "Log Temizle") {
                ble.clearLogs()
            }
        }
    }

    private func consoleActionButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(StudioTheme.crimson)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StudioTheme.surfaceGlass))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StudioTheme.surfaceBorder, lineWidth: 1))
        }
        .buttonStyle(TactileButtonStyle())
    }

    private var customHexBar: some View {
        HStack(spacing: 8) {
            TextField("Hex (örn: AB0003FF7180)", text: $customHexInput)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.white)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StudioTheme.surfaceGlass))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(StudioTheme.surfaceBorder, lineWidth: 1))

            Button("Gönder") {
                ble.sendCustomHex(customHexInput)
            }
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StudioTheme.crimson))
            .buttonStyle(TactileButtonStyle())
        }
    }

    private var packetLogCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paket Günlüğü")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)

            StudioGlassCard(cornerRadius: 16, padding: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if ble.logs.isEmpty {
                        Text("Henüz paket kaydı yok.")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(StudioTheme.textSecondary)
                    } else {
                        ForEach(ble.logs.prefix(25)) { entry in
                            HStack(alignment: .top, spacing: 6) {
                                Text("[\(entry.timestamp)]")
                                    .foregroundColor(StudioTheme.textSecondary)
                                Text(entry.direction.rawValue)
                                    .fontWeight(.bold)
                                    .foregroundColor(directionColor(entry.direction))
                                Text(entry.message)
                                    .foregroundColor(.white.opacity(0.9))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(size: 11, design: .monospaced))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func directionColor(_ dir: BLELogEntry.Direction) -> Color {
        switch dir {
        case .tx: return StudioTheme.crimson
        case .rx: return StudioTheme.emerald
        case .ota: return StudioTheme.amber
        case .sys: return Color(hex: "#38BDF8")
        }
    }
}
