import CoreLocation
import MapKit
import SwiftUI

/// The place a timed habit happens: a map with its circle, the coordinates (paste them, or
/// use where you are now) and how wide it is. Arriving and leaving then ask about the timer.
struct PlaceSection: View {
    @Binding var place: Place?
    var color: Color

    @State private var typed = ""
    @State private var locating: Locator?
    @State private var status = PlaceWatcher.shared.authorization

    var body: some View {
        Section {
            Toggle("Arrive & Leave Alerts", isOn: Binding(
                get: { place != nil },
                set: { on in
                    withAnimation(.keves) { place = on ? (place ?? Place(latitude: 0, longitude: 0)) : nil }
                    if on { PlaceWatcher.shared.requestAccess() }
                }
            ))
            if let place {
                if place.latitude != 0 || place.longitude != 0 {
                    map(place)
                        .frame(height: 170)
                        .clipShape(.rect(cornerRadius: 14, style: .continuous))
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                TextField("Paste coordinates, like 40.7580, -73.9855", text: $typed)
                    .keyboardType(.numbersAndPunctuation)
                    .font(.body.monospacedDigit())
                    .onSubmit(readTyped)
                    .onChange(of: typed) { readTyped() }
                Button("Use Where I Am Now", systemImage: "location.fill") {
                    locating = Locator { coordinate in
                        self.place?.latitude = coordinate.latitude
                        self.place?.longitude = coordinate.longitude
                        typed = Self.text(coordinate.latitude, coordinate.longitude)
                        locating = nil
                    }
                }
                Picker("Size", selection: Binding(get: { place.radius }, set: { self.place?.radius = $0 })) {
                    Text("Building · 100 m").tag(100.0)
                    Text("Block · 150 m").tag(150.0)
                    Text("Wide · 250 m").tag(250.0)
                }
            }
        } header: {
            Text("Place")
        } footer: {
            if place != nil { Text(footer) }
        }
        .onAppear {
            if let place, place.latitude != 0 { typed = Self.text(place.latitude, place.longitude) }
            status = PlaceWatcher.shared.authorization
        }
    }

    private var footer: String {
        switch status {
        case .authorizedAlways:
            PlaceWatcher.shared.isPrecise
                ? String(localized: "Getting there asks to start the timer from that moment; leaving asks to stop it when you left. iOS notices within a minute or two, so each lets you adjust the time.")
                : String(localized: "Turn on Precise Location for Keves in Settings, or iOS can't notice a single building.")
        case .denied, .restricted:
            String(localized: "Location is off for Keves. Turn it on in Settings › Keves › Location, and choose Always.")
        default:
            String(localized: "Choose Always when iOS asks, so Keves notices even when it's closed. You can change it in Settings › Keves › Location.")
        }
    }

    private func map(_ place: Place) -> some View {
        let center = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
        return Map(initialPosition: .camera(MapCamera(centerCoordinate: center, distance: place.radius * 7)), interactionModes: []) {
            MapCircle(center: center, radius: place.radius)
                .foregroundStyle(color.opacity(0.22))
                .stroke(color, lineWidth: 2)
            Marker("", coordinate: center)
                .tint(color)
        }
        .id(place)
    }

    /// "40.758000, -73.985500" → the place's center.
    private func readTyped() {
        let numbers = typed.split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { Double($0) }
        guard numbers.count == 2, abs(numbers[0]) <= 90, abs(numbers[1]) <= 180 else { return }
        place?.latitude = numbers[0]
        place?.longitude = numbers[1]
    }

    private static func text(_ lat: Double, _ lon: Double) -> String {
        "\(lat.formatted(.number.precision(.fractionLength(6)).grouping(.never))), \(lon.formatted(.number.precision(.fractionLength(6)).grouping(.never)))"
    }
}

/// Asks once for where you are.
private final class Locator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let found: @MainActor (CLLocationCoordinate2D) -> Void

    init(found: @escaping @MainActor (CLLocationCoordinate2D) -> Void) {
        self.found = found
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        let found = found
        Task { @MainActor in found(coordinate) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
