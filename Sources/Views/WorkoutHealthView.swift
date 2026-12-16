import SwiftUI
import MapKit

struct WorkoutHealthView: View {
    @ObservedObject var ble: Ultra8BLEManager
    @ObservedObject var weatherService: WeatherWorkoutService
    @ObservedObject var aiEngine: WatchfaceAIEngine
    @ObservedObject var healthBridge: HealthKitBridge
    @Binding var savedState: SavedStudioState
    let onSaveState: () -> Void

    private let activityTypes = ["Yürüyüş", "Koşu", "Bisiklet"]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                headerRow
                gpsWorkoutCard
                aiCoachCard
                appleHealthCard
                if !savedState.workouts.isEmpty {
                    workoutHistoryCard
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "figure.run")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(StudioTheme.crimson)
            Text("Antrenman & Sağlık")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)
            Spacer()
        }
    }

    // MARK: - Mi Fitness Style GPS Map Workout

    private var gpsWorkoutCard: some View {
        StudioGlassCard(cornerRadius: 20, padding: 14) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    ForEach(activityTypes, id: \.self) { type in
                        let selected = weatherService.selectedActivity == type
                        Button {
                            guard !weatherService.isWorkoutActive else { return }
                            AppHaptics.light()
                            weatherService.selectedActivity = type
                        } label: {
                            Text(type)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 10).fill(selected ? StudioTheme.crimson.opacity(0.4) : Color.white.opacity(0.06)))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? StudioTheme.crimson : StudioTheme.surfaceBorder, lineWidth: 1))
                        }
                        .buttonStyle(TactileButtonStyle())
                    }
                }

                RouteMapRepresentable(coordinates: weatherService.routeCoordinates)
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StudioTheme.surfaceBorder, lineWidth: 1))

                HStack(spacing: 8) {
                    workoutStatBox(label: "Süre", value: weatherService.formattedDuration)
                    workoutStatBox(label: "Mesafe", value: String(format: "%.2f km", weatherService.distanceMeters / 1000.0))
                    workoutStatBox(label: "Tempo", value: weatherService.formattedPace)
                    workoutStatBox(label: "Kalori", value: "\(weatherService.estimatedCalories)")
                }

                Button {
                    if weatherService.isWorkoutActive {
                        let rec = weatherService.stopWorkout()
                        savedState.workouts.insert(rec, at: 0)
                        if savedState.workouts.count > 20 { savedState.workouts.removeLast() }
                        onSaveState()
                    } else {
                        weatherService.startWorkout(type: weatherService.selectedActivity)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: weatherService.isWorkoutActive ? "stop.fill" : "play.fill")
                        Text(weatherService.isWorkoutActive ? "Antrenmanı Bitir ve Kaydet" : "GPS Antrenmanı Başlat")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(weatherService.isWorkoutActive ? StudioTheme.amber : StudioTheme.crimson))
                }
                .buttonStyle(TactileButtonStyle())
            }
        }
    }

    private func workoutStatBox(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.system(size: 10.5))
                .foregroundColor(StudioTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
    }

    // MARK: - Zepp Coach Style AI Health Assistant

    private var aiCoachCard: some View {
        StudioGlassCard(cornerRadius: 18, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "sparkles").foregroundColor(StudioTheme.crimson)
                    Text("AI Sağlık & Antrenman Koçu")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Button {
                        aiEngine.generateHealthCoachAdvice(
                            steps: ble.stepCount,
                            goal: ble.stepGoal,
                            heartRate: ble.heartRateBPM,
                            readiness: ble.readinessScore,
                            weather: weatherService.currentWeather,
                            useCloudAI: savedState.useCloudAI,
                            apiKey: savedState.geminiAPIKey
                        )
                    } label: {
                        if aiEngine.isCoachLoading {
                            ProgressView().tint(.white)
                        } else {
                            Text("Analiz Et")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(StudioTheme.crimson))
                        }
                    }
                    .buttonStyle(TactileButtonStyle())
                }

                Text(aiEngine.coachSummary)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Apple HealthKit Sync Card

    private var appleHealthCard: some View {
        StudioGlassCard(cornerRadius: 16, padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 26))
                    .foregroundColor(Color(hex: "#FF375F"))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Apple Sağlık (HealthKit)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(.white)
                    Text(healthBridge.statusText)
                        .font(.system(size: 11))
                        .foregroundColor(StudioTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button {
                    healthBridge.syncMetricsToAppleHealth(steps: ble.stepCount, heartRate: ble.heartRateBPM)
                } label: {
                    if healthBridge.isSyncing {
                        ProgressView().tint(.white)
                    } else {
                        Text("Aktar")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color(hex: "#FF375F")))
                    }
                }
                .buttonStyle(TactileButtonStyle())
            }
        }
    }

    // MARK: - Workout History

    private var workoutHistoryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Son Antrenmanlar")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
            ForEach(savedState.workouts.prefix(5)) { rec in
                StudioGlassCard(cornerRadius: 14, padding: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rec.activityType)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                            Text(String(format: "%.2f km • %d dk • %d kcal", rec.distanceMeters / 1000.0, max(1, rec.durationSeconds / 60), rec.calories))
                                .font(.system(size: 11.5))
                                .foregroundColor(StudioTheme.textSecondary)
                        }
                        Spacer()
                        Text(rec.date, style: .date)
                            .font(.system(size: 11))
                            .foregroundColor(StudioTheme.textSecondary)
                    }
                }
            }
        }
    }
}

struct RouteMapRepresentable: UIViewRepresentable {
    let coordinates: [CLLocationCoordinate2D]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.userTrackingMode = .follow
        map.overrideUserInterfaceStyle = .dark
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        uiView.removeOverlays(uiView.overlays)
        guard coordinates.count >= 2 else { return }
        let polyline = MKPolyline(coordinates: coordinates, count: coordinates.count)
        uiView.addOverlay(polyline)
        if let last = coordinates.last {
            let region = MKCoordinateRegion(center: last, latitudinalMeters: 350, longitudinalMeters: 350)
            uiView.setRegion(region, animated: true)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let poly = overlay as? MKPolyline {
                let r = MKPolylineRenderer(polyline: poly)
                r.strokeColor = UIColor(red: 0.90, green: 0.15, blue: 0.13, alpha: 1.0)
                r.lineWidth = 4.5
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
