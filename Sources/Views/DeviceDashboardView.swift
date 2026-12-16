import SwiftUI

struct DeviceDashboardView: View {
    @ObservedObject var ble: Ultra8BLEManager
    @ObservedObject var weatherService: WeatherWorkoutService
    @Binding var savedState: SavedStudioState
    let onSaveState: () -> Void

    @State private var showScannerSheet: Bool = false
    @State private var showAlarmsSheet: Bool = false
    @State private var showSleepSheet: Bool = false
    @State private var showHiddenBLESheet: Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                topStatusBar
                watchHeroPreview
                activityRingsCard
                weatherPushCard
                actionGrid
                alarmsAndRemindersBanner
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
        .sheet(isPresented: $showScannerSheet) {
            BLEScannerSheetView(ble: ble)
        }
        .sheet(isPresented: $showAlarmsSheet) {
            AlarmsRemindersSheetView(ble: ble, savedState: $savedState, onSave: onSaveState)
        }
        .sheet(isPresented: $showSleepSheet) {
            SleepScheduleSheetView(ble: ble, savedState: $savedState, onSave: onSaveState)
        }
        .sheet(isPresented: $showHiddenBLESheet) {
            NavigationStack {
                ZStack {
                    StudioTheme.bgPrimary.ignoresSafeArea()
                    BLEConsoleView(ble: ble)
                }
                .navigationTitle("Geliştirici BLE")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Kapat") { showHiddenBLESheet = false }
                            .foregroundColor(StudioTheme.crimson)
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    // MARK: - Top Bar

    private var topStatusBar: some View {
        VStack(spacing: 12) {
            Button {
                AppHaptics.light()
                showScannerSheet = true
                if !ble.isConnected { ble.startScan() }
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(ble.isConnected ? StudioTheme.emerald : (ble.isReconnecting ? StudioTheme.amber : StudioTheme.crimson))
                        .frame(width: 8, height: 8)
                    Text(ble.isConnected ? "\(ble.connectedName) • Kalıcı Bağlı" : (ble.isReconnecting ? "Yeniden Bağlanıyor..." : "Ultra8mini • Kapalı"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(StudioTheme.surfaceGlass))
                .overlay(Capsule().stroke(StudioTheme.surfaceBorder, lineWidth: 1))
            }
            .buttonStyle(TactileButtonStyle())

            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "applewatch")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                    Text("Cihaz")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.white)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        AppHaptics.light()
                        showHiddenBLESheet = true
                    } label: {
                        Image(systemName: "terminal")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(StudioTheme.textSecondary)
                            .padding(8)
                            .background(Circle().fill(StudioTheme.surfaceGlass))
                            .overlay(Circle().stroke(StudioTheme.surfaceBorder, lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())

                    Button {
                        AppHaptics.light()
                        if ble.isConnected || ble.isReconnecting {
                            ble.disconnect()
                        } else {
                            ble.userDisconnected = false
                            showScannerSheet = true
                            ble.startScan()
                        }
                    } label: {
                        Text((ble.isConnected || ble.isReconnecting) ? "Bağlantıyı Kes" : "Bağlan")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor((ble.isConnected || ble.isReconnecting) ? StudioTheme.crimson : StudioTheme.emerald)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(StudioTheme.surfaceGlass))
                            .overlay(Capsule().stroke(StudioTheme.surfaceBorder, lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())
                }
            }
        }
    }

    // MARK: - Watch Hero

    private var watchHeroPreview: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [StudioTheme.crimson.opacity(0.28), Color.clear], center: .center, startRadius: 12, endRadius: 115))
                    .frame(width: 210, height: 210)

                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(hex: "#191C24"))
                    .frame(width: 96, height: 216)

                ZStack {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "#2D313B"), Color(hex: "#181B22")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 146, height: 172)
                        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1.5))

                    RoundedRectangle(cornerRadius: 23, style: .continuous)
                        .fill(Color(hex: "#06070A"))
                        .frame(width: 130, height: 156)

                    let progress = CGFloat(max(0, min(100, ble.batteryLevel))) / 100.0
                    Circle().stroke(Color.white.opacity(0.10), lineWidth: 9).frame(width: 86, height: 86)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(StudioTheme.crimson, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 86, height: 86)

                    VStack(spacing: 1) {
                        Text("\(ble.batteryLevel)%")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        Text(ble.isConnected ? "AKTİF" : "BEKLEMEDE")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(StudioTheme.textSecondary)
                    }
                }
                .overlay(alignment: .trailing) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color(hex: "#454A57"))
                        .frame(width: 6, height: 30)
                        .offset(x: 5, y: -22)
                }
            }

            Text("Batarya %\(ble.batteryLevel) • Enerji Skoru \(ble.readinessScore)/100")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(StudioTheme.textSecondary)
        }
    }

    // MARK: - 3-Ring Activity & Live HR Card (Mi Fitness + Zepp Style)

    private var activityRingsCard: some View {
        let stepProg = min(1.0, Double(ble.stepCount) / Double(max(1, ble.stepGoal)))
        let calProg = min(1.0, Double(ble.caloriesBurned) / 500.0)
        let minProg = min(1.0, Double(ble.activeMinutes) / 60.0)

        return StudioGlassCard(cornerRadius: 20, padding: 14) {
            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    ZStack {
                        ringTrack(progress: stepProg, color: StudioTheme.crimson, size: 78, lineWidth: 8)
                        ringTrack(progress: calProg, color: StudioTheme.amber, size: 58, lineWidth: 7)
                        ringTrack(progress: minProg, color: StudioTheme.emerald, size: 40, lineWidth: 6)
                    }
                    .frame(width: 84, height: 84)

                    VStack(alignment: .leading, spacing: 6) {
                        metricRow(color: StudioTheme.crimson, label: "Adım", value: "\(ble.stepCount) / \(ble.stepGoal)")
                        metricRow(color: StudioTheme.amber, label: "Kalori", value: "\(ble.caloriesBurned) kcal")
                        metricRow(color: StudioTheme.emerald, label: "Aktif", value: "\(ble.activeMinutes) dk")
                    }
                    Spacer()
                }

                Divider().background(Color.white.opacity(0.12))

                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "heart.fill")
                            .foregroundColor(StudioTheme.crimson)
                        Text("\(ble.heartRateBPM) BPM")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Button {
                        ble.toggleHeartRateMeasurement()
                    } label: {
                        Text(ble.isMeasuringHR ? "Ölçülüyor..." : "Nabız Ölç")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(ble.isMeasuringHR ? StudioTheme.amber : StudioTheme.crimson))
                    }
                    .buttonStyle(TactileButtonStyle())

                    Button {
                        ble.requestHealthSync()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(7)
                            .background(Circle().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(TactileButtonStyle())
                }
            }
        }
    }

    private func ringTrack(progress: Double, color: Color, size: CGFloat, lineWidth: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth).frame(width: size, height: size)
            Circle()
                .trim(from: 0, to: CGFloat(max(0.03, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size, height: size)
        }
    }

    private func metricRow(color: Color, label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(StudioTheme.textSecondary)
            Text(value)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)
        }
    }

    // MARK: - Live Weather Push Card

    private var weatherPushCard: some View {
        StudioGlassCard(cornerRadius: 16, padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: weatherService.currentWeather?.sfSymbol ?? "cloud.sun.fill")
                    .font(.system(size: 24))
                    .foregroundColor(StudioTheme.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Canlı Hava Durumu")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Text(weatherService.weatherStatusText)
                        .font(.system(size: 11.5))
                        .foregroundColor(StudioTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    AppHaptics.light()
                    weatherService.fetchWeatherAndPush { snap in
                        ble.pushWeatherToWatch(snap)
                    }
                } label: {
                    if weatherService.isFetchingWeather {
                        ProgressView().tint(.white)
                    } else {
                        Text("Saate At")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(StudioTheme.crimson))
                    }
                }
                .buttonStyle(TactileButtonStyle())
            }
        }
    }

    // MARK: - Quick Controls Grid

    private var actionGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: cols, spacing: 12) {
            actionTile(icon: "arrow.triangle.2.circlepath", title: "Saati Eşitle", subtitle: "Tarih & 24s", isActive: false) {
                ble.syncCurrentTime()
            }
            actionTile(icon: "scope", title: "Saati Bul", subtitle: "Titret (0x71)", isActive: false) {
                ble.findWatch()
            }
            actionTile(icon: "hand.raised.fill", title: "Bilek Uyandır", subtitle: ble.raiseToWakeEnabled ? "Açık" : "Kapalı", isActive: ble.raiseToWakeEnabled) {
                ble.toggleRaiseToWake()
            }
            actionTile(icon: "moon.zzz.fill", title: "Uyku / DND", subtitle: savedState.sleepSchedule.isEnabled ? "\(savedState.sleepSchedule.startHour):\(String(format: "%02d", savedState.sleepSchedule.startMinute))–\(savedState.sleepSchedule.endHour):\(String(format: "%02d", savedState.sleepSchedule.endMinute))" : "Kapalı", isActive: savedState.sleepSchedule.isEnabled) {
                showSleepSheet = true
            }
        }
    }

    private func actionTile(icon: String, title: String, subtitle: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(isActive ? StudioTheme.crimson : Color(hex: "#FF4D4A"))
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(StudioTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(isActive ? StudioTheme.crimsonSoft : StudioTheme.surfaceGlass))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(isActive ? StudioTheme.crimson.opacity(0.65) : StudioTheme.surfaceBorder, lineWidth: 1))
        }
        .buttonStyle(TactileButtonStyle())
    }

    // MARK: - Alarms & Reminders Launcher

    private var alarmsAndRemindersBanner: some View {
        Button {
            AppHaptics.light()
            showAlarmsSheet = true
        } label: {
            StudioGlassCard(cornerRadius: 16, padding: 14) {
                HStack {
                    Image(systemName: "alarm.fill")
                        .font(.system(size: 18))
                        .foregroundColor(StudioTheme.crimson)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Saat Alarmları & Hatırlatıcılar")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(.white)
                        Text("Titreşimli alarm, oturma ve su içme uyarıları")
                            .font(.system(size: 11.5))
                            .foregroundColor(StudioTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(StudioTheme.textSecondary)
                }
            }
        }
        .buttonStyle(TactileButtonStyle())
    }
}

// MARK: - Smart Watch-Only BLE Scanner Sheet

struct BLEScannerSheetView: View {
    @ObservedObject var ble: Ultra8BLEManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.bgPrimary.ignoresSafeArea()
                VStack(spacing: 14) {
                    if ble.discoveredWatches.isEmpty {
                        VStack(spacing: 10) {
                            ProgressView().tint(StudioTheme.crimson)
                            Text("Akıllı saatler taranıyor...")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("İsimsiz BLE cihazları otomatik filtrelenir. Ultra8mini sistemde bağlıysa otomatik listelenir.")
                                .font(.caption)
                                .foregroundColor(StudioTheme.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                        .padding(.top, 60)
                    } else {
                        List {
                            ForEach(ble.discoveredWatches) { item in
                                Button {
                                    ble.connect(to: item)
                                    dismiss()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(item.name)
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundColor(item.isTargetUltra8 ? StudioTheme.crimson : .white)
                                                if item.isSystemConnected {
                                                    Text("iOS Bağlı")
                                                        .font(.system(size: 10, weight: .bold))
                                                        .foregroundColor(.black)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Capsule().fill(StudioTheme.emerald))
                                                }
                                            }
                                            Text("RSSI: \(item.rssi) dBm")
                                                .font(.caption)
                                                .foregroundColor(StudioTheme.textSecondary)
                                        }
                                        Spacer()
                                        Text("Bağlan")
                                            .font(.caption.bold())
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(StudioTheme.crimson))
                                    }
                                }
                                .listRowBackground(StudioTheme.bgSecondary)
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                    Spacer()
                }
            }
            .navigationTitle("Akıllı Saat Tarayıcı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Kapat") { dismiss() }.foregroundColor(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ble.isScanning ? "Durdur" : "Tara") {
                        if ble.isScanning { ble.stopScan() } else { ble.startScan() }
                    }
                    .foregroundColor(StudioTheme.crimson)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Alarms & Reminders Sheet

struct AlarmsRemindersSheetView: View {
    @ObservedObject var ble: Ultra8BLEManager
    @Binding var savedState: SavedStudioState
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.bgPrimary.ignoresSafeArea()
                Form {
                    Section("Saat Alarmları (Titreşim)") {
                        ForEach($savedState.alarms) { $alarm in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(alarm.label).font(.subheadline.bold())
                                    Text(String(format: "%02d:%02d", alarm.hour, alarm.minute))
                                        .font(.title3.monospacedDigit().bold())
                                        .foregroundColor(StudioTheme.crimson)
                                }
                                Spacer()
                                Stepper("", value: $alarm.hour, in: 0...23).labelsHidden()
                                Toggle("", isOn: $alarm.isEnabled)
                                    .labelsHidden()
                                    .tint(StudioTheme.crimson)
                                    .onChange(of: alarm.isEnabled) { _ in
                                        ble.syncAlarm(alarm)
                                        onSave()
                                    }
                            }
                            .listRowBackground(StudioTheme.bgSecondary)
                        }
                    }

                    Section("Sağlık Hatırlatıcıları") {
                        Toggle("Oturma Uyarısı (Her \(savedState.reminders.sedentaryIntervalMinutes) dk)", isOn: $savedState.reminders.sedentaryEnabled)
                            .tint(StudioTheme.crimson)
                        Toggle("Su İçme Uyarısı (Her \(savedState.reminders.waterIntervalMinutes) dk)", isOn: $savedState.reminders.waterEnabled)
                            .tint(StudioTheme.crimson)
                    }
                    .listRowBackground(StudioTheme.bgSecondary)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Alarmlar & Uyarılar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Saate Yaz") {
                        for a in savedState.alarms { ble.syncAlarm(a) }
                        ble.syncReminders(savedState.reminders)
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

// MARK: - Sleep Schedule Sheet (Mi Fitness Style)

struct SleepScheduleSheetView: View {
    @ObservedObject var ble: Ultra8BLEManager
    @Binding var savedState: SavedStudioState
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.bgPrimary.ignoresSafeArea()
                Form {
                    Section("Zamanlanmış Uyku Modu") {
                        Toggle("Uyku / Rahatsız Etme Aktif", isOn: $savedState.sleepSchedule.isEnabled)
                            .tint(StudioTheme.crimson)
                        Stepper("Başlangıç Saati: \(savedState.sleepSchedule.startHour):\(String(format: "%02d", savedState.sleepSchedule.startMinute))", value: $savedState.sleepSchedule.startHour, in: 18...23)
                        Stepper("Bitiş Saati: \(savedState.sleepSchedule.endHour):\(String(format: "%02d", savedState.sleepSchedule.endMinute))", value: $savedState.sleepSchedule.endHour, in: 4...11)
                        Toggle("Uyku saatinde Bilek Uyandırmayı Kapat", isOn: $savedState.sleepSchedule.disableRaiseToWake)
                            .tint(StudioTheme.crimson)
                    }
                    .listRowBackground(StudioTheme.bgSecondary)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Uyku Takvimi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Uygula") {
                        ble.applySleepSchedule(savedState.sleepSchedule)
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
