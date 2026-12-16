import Foundation
import CoreLocation
import Combine

final class WeatherWorkoutService: NSObject, ObservableObject {
    @Published var currentWeather: WeatherSnapshot? = nil
    @Published var weatherStatusText: String = "Hava durumu bekleniyor"
    @Published var isFetchingWeather: Bool = false

    // GPS Workout state
    @Published var isWorkoutActive: Bool = false
    @Published var selectedActivity: String = "Yürüyüş"
    @Published var elapsedSeconds: Int = 0
    @Published var distanceMeters: Double = 0.0
    @Published var routeCoordinates: [CLLocationCoordinate2D] = []
    @Published var locationAuthStatus: CLAuthorizationStatus = .notDetermined

    private let locationManager = CLLocationManager()
    private var lastLocation: CLLocation?
    private var workoutTimer: Timer?
    private var pendingWeatherPush: ((WeatherSnapshot) -> Void)?

    var estimatedCalories: Int {
        let factor = selectedActivity == "Koşu" ? 0.075 : 0.048
        return max(0, Int(distanceMeters * factor))
    }

    var formattedPace: String {
        guard distanceMeters >= 50, elapsedSeconds > 0 else { return "--:--" }
        let secPerKm = Double(elapsedSeconds) / (distanceMeters / 1000.0)
        let mins = Int(secPerKm) / 60
        let secs = Int(secPerKm) % 60
        return String(format: "%d:%02d", mins, secs)
    }

    var formattedDuration: String {
        let h = elapsedSeconds / 3600
        let m = (elapsedSeconds % 3600) / 60
        let s = elapsedSeconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 5
        locationAuthStatus = locationManager.authorizationStatus
    }

    // MARK: - Live Weather via Free Open-Meteo API

    func fetchWeatherAndPush(onResult: @escaping (WeatherSnapshot) -> Void) {
        isFetchingWeather = true
        weatherStatusText = "Konum alınıyor..."
        pendingWeatherPush = onResult

        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if status == .denied || status == .restricted {
            // Fallback to Eskişehir coordinates if location denied
            fetchOpenMeteo(lat: 39.7767, lon: 30.5206)
        } else {
            locationManager.requestLocation()
        }
    }

    private func fetchOpenMeteo(lat: Double, lon: Double) {
        let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current_weather=true"
        guard let url = URL(string: urlStr) else {
            isFetchingWeather = false
            return
        }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, err in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.isFetchingWeather = false
                if let err = err {
                    self.weatherStatusText = "Hava alınamadı: \(err.localizedDescription)"
                    return
                }
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let cur = json["current_weather"] as? [String: Any],
                      let tempDouble = cur["temperature"] as? Double else {
                    self.weatherStatusText = "Hava verisi çözülemedi"
                    return
                }
                let code = (cur["weathercode"] as? Int) ?? 0
                let mapped = self.mapWMOWeatherCode(code)
                let snap = WeatherSnapshot(
                    temperatureC: Int(round(tempDouble)),
                    weatherCode: code,
                    descriptionTR: mapped.text,
                    sfSymbol: mapped.icon,
                    wearfitCode: mapped.wearfit,
                    updatedAt: Date()
                )
                self.currentWeather = snap
                self.weatherStatusText = "\(snap.temperatureC)°C • \(snap.descriptionTR)"
                self.pendingWeatherPush?(snap)
                self.pendingWeatherPush = nil
            }
        }.resume()
    }

    private func mapWMOWeatherCode(_ code: Int) -> (text: String, icon: String, wearfit: UInt8) {
        switch code {
        case 0: return ("Açık", "sun.max.fill", 0x00)
        case 1, 2, 3: return ("Parçalı Bulutlu", "cloud.sun.fill", 0x01)
        case 45, 48: return ("Sisli", "cloud.fog.fill", 0x02)
        case 51...67, 80...82: return ("Yağmurlu", "cloud.rain.fill", 0x03)
        case 71...77, 85, 86: return ("Karlı", "cloud.snow.fill", 0x04)
        case 95...99: return ("Fırtınalı", "cloud.bolt.rain.fill", 0x05)
        default: return ("Bulutlu", "cloud.fill", 0x01)
        }
    }

    // MARK: - GPS Workout Recording

    func startWorkout(type: String) {
        selectedActivity = type
        elapsedSeconds = 0
        distanceMeters = 0
        routeCoordinates.removeAll()
        lastLocation = nil
        isWorkoutActive = true

        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
        locationManager.startUpdatingLocation()

        workoutTimer?.invalidate()
        workoutTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.elapsedSeconds += 1
        }
        AppHaptics.medium()
    }

    func stopWorkout() -> WorkoutSessionRecord {
        isWorkoutActive = false
        workoutTimer?.invalidate()
        workoutTimer = nil
        locationManager.stopUpdatingLocation()
        AppHaptics.success()

        return WorkoutSessionRecord(
            activityType: selectedActivity,
            durationSeconds: elapsedSeconds,
            distanceMeters: distanceMeters,
            calories: estimatedCalories
        )
    }
}

extension WeatherWorkoutService: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        locationAuthStatus = manager.authorizationStatus
        if (locationAuthStatus == .authorizedWhenInUse || locationAuthStatus == .authorizedAlways), isFetchingWeather {
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }

        if isFetchingWeather {
            fetchOpenMeteo(lat: latest.coordinate.latitude, lon: latest.coordinate.longitude)
        }

        if isWorkoutActive {
            if let prev = lastLocation {
                let delta = latest.distance(from: prev)
                if delta > 2.0 && delta < 120.0 {
                    distanceMeters += delta
                }
            }
            lastLocation = latest
            routeCoordinates.append(latest.coordinate)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if isFetchingWeather {
            // Fallback to default coordinates on transient GPS error
            fetchOpenMeteo(lat: 39.7767, lon: 30.5206)
        }
    }
}
