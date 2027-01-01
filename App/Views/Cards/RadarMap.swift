import MapKit
import os
import SwiftUI

/// The radar on a map, played from half an hour ago to two hours ahead.
struct RadarMapView: View {
    var radar: Radar
    var place: Place
    var forecast: Forecast
    var interactive: Bool

    @State private var images: [CGImage] = []
    @State private var index = 0
    @State private var isPlaying = false

    private struct Shown: Equatable {
        var place: Place
        var start: Date?
    }

    var body: some View {
        VStack(spacing: 6) {
            RadarMap(place: place, image: images.indices.contains(index) ? images[index] : nil, interactive: interactive)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack(spacing: 10) {
                Button { isPlaying.toggle() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill").frame(width: 32, height: 32)
                }
                .accessibilityLabel(isPlaying ? "Pause" : "Play")
                Slider(value: Binding(get: { Double(index) }, set: { index = Int($0.rounded()); isPlaying = false }),
                       in: 0...Double(max(radar.frames.count - 1, 1)), step: 1)
                    .accessibilityLabel("Radar time")
                Text(radar.frames.indices.contains(index) ? forecast.clock(radar.frames[index].date) : "–")
                    .font(.footnote.monospacedDigit())
            }
            .padding(.horizontal, 4)
            legend
        }
        .task(id: Shown(place: place, start: radar.frames.first?.date)) {
            let data = radar, spot = place
            let drawn = await Task.detached(priority: .userInitiated) { RadarPicture.images(data, around: spot) }.value
            guard !Task.isCancelled else { return }
            images = drawn
            // Fresh pictures don't make a playing radar jump.
            if !isPlaying { index = data.frames.lastIndex { $0.date <= .now } ?? 0 }
        }
        .task(id: isPlaying) {
            while isPlaying, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(350))
                if isPlaying { index = (index + 1) % max(radar.frames.count, 1) }
            }
        }
    }
}

extension RadarMapView {
    /// What the colours mean, and whether the picture on show was measured or is a forecast.
    private var legend: some View {
        HStack(spacing: 10) {
            ForEach([("Light", 0.3), ("Moderate", 3), ("Heavy", 15)], id: \.0) { name, rate in
                HStack(spacing: 4) {
                    Circle().fill(RadarPicture.swatch(rate)).frame(width: 9, height: 9)
                    Text(name)
                }
            }
            Spacer(minLength: 0)
            if radar.frames.indices.contains(index) {
                Text(radar.frames[index].date <= .now ? "Measured" : "Forecast").fontWeight(.bold)
            }
        }
        .font(.caption).foregroundStyle(Palette.muted).padding(.horizontal, 4)
    }
}

/// Redraws the radar grid to match the map's projection.
enum RadarPicture {
    static let size = 320

    /// The area the picture covers: about 90 km each way.
    static func area(around place: Place) -> MKMapRect {
        let latitude = 0.8, longitude = 0.8 / max(cos(place.latitude * .pi / 180), 0.3)
        let northWest = MKMapPoint(CLLocationCoordinate2D(latitude: place.latitude + latitude,
                                                          longitude: place.longitude - longitude))
        let southEast = MKMapPoint(CLLocationCoordinate2D(latitude: place.latitude - latitude,
                                                          longitude: place.longitude + longitude))
        return MKMapRect(x: northWest.x, y: northWest.y,
                         width: southEast.x - northWest.x, height: southEast.y - northWest.y)
    }

    static func images(_ radar: Radar, around place: Place) -> [CGImage] {
        let area = area(around: place)
        // Which radar cell each pixel shows; the same for every frame.
        var cells = [Int](repeating: -1, count: size * size)
        for row in 0..<size {
            for column in 0..<size {
                let point = MKMapPoint(x: area.minX + area.width * (Double(column) + 0.5) / Double(size),
                                       y: area.minY + area.height * (Double(row) + 0.5) / Double(size))
                let spot = point.coordinate
                let cell = RadarGrid.cell(latitude: spot.latitude, longitude: spot.longitude)
                let x = Int(cell.x.rounded()) - radar.left, y = Int(cell.y.rounded()) - radar.top
                if x >= 0, x < radar.width, y >= 0, y < radar.height { cells[row * size + column] = y * radar.width + x }
            }
        }
        return radar.frames.compactMap { frame in
            let pixels = cells.map { cell -> UInt32 in
                guard cell >= 0, cell < frame.values.count else { return 0 }
                return colors[min(max(Int(frame.values[cell]), 0), colors.count - 1)]
            }
            guard let provider = CGDataProvider(data: pixels.withUnsafeBytes { Data($0) } as CFData) else { return nil }
            return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                           space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }
    }

    static func swatch(_ rate: Double) -> Color {
        guard let (red, green, blue) = color(rate) else { return .clear }
        return Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }

    /// The colour of each radar value as red, green, blue and alpha bytes. The last stands for all above it.
    private static let colors: [UInt32] = (0...210).map { value in
        guard let color = color(Double(value) * 0.12) else { return 0 }
        return UInt32(color.0) | UInt32(color.1) << 8 | UInt32(color.2) << 16 | 255 << 24
    }

    /// From light blue through yellow to red, by millimetres per hour.
    private static func color(_ rate: Double) -> (UInt8, UInt8, UInt8)? {
        switch rate {
        case ..<0.1: nil
        case ..<0.5: (150, 215, 255)
        case ..<2: (60, 160, 255)
        case ..<5: (40, 90, 230)
        case ..<10: (250, 210, 60)
        case ..<25: (240, 110, 40)
        default: (200, 40, 150)
        }
    }
}

private final class RadarOverlay: NSObject, MKOverlay {
    let boundingMapRect: MKMapRect
    let coordinate: CLLocationCoordinate2D

    init(area: MKMapRect) {
        boundingMapRect = area
        coordinate = MKMapPoint(x: area.midX, y: area.midY).coordinate
    }
}

private final class RadarRenderer: MKOverlayRenderer {
    /// Set on the main thread and read on the map's drawing threads.
    private let shown = OSAllocatedUnfairLock<CGImage?>(uncheckedState: nil)
    var image: CGImage? {
        get { shown.withLockUnchecked { $0 } }
        set { shown.withLockUnchecked { $0 = newValue } }
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let area = rect(for: overlay.boundingMapRect)
        // The edge of the picture, so that it doesn't look like the end of the rain.
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.6).cgColor)
        context.setLineWidth(2 / zoomScale)
        context.setLineDash(phase: 0, lengths: [6 / zoomScale, 5 / zoomScale])
        context.stroke(area)
        guard let image else { return }
        // Core Graphics draws images upside down in this context.
        context.translateBy(x: area.minX, y: area.maxY)
        context.scaleBy(x: 1, y: -1)
        context.setAlpha(0.7)
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(origin: .zero, size: area.size))
    }
}

private struct RadarMap: UIViewRepresentable {
    var place: Place
    var image: CGImage?
    var interactive: Bool

    final class Coordinator: NSObject, MKMapViewDelegate {
        var renderer: RadarRenderer?
        var placeShown: Place?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let renderer = RadarRenderer(overlay: overlay)
            renderer.image = self.renderer?.image
            self.renderer = renderer
            return renderer
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.isScrollEnabled = interactive
        map.isZoomEnabled = interactive
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.pointOfInterestFilter = .excludingAll
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.placeShown != place {
            coordinator.placeShown = place
            coordinator.renderer = nil
            let centre = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
            map.removeOverlays(map.overlays)
            map.removeAnnotations(map.annotations)
            map.setRegion(MKCoordinateRegion(center: centre, latitudinalMeters: 120_000, longitudinalMeters: 120_000),
                          animated: false)
            map.addOverlay(RadarOverlay(area: RadarPicture.area(around: place)), level: .aboveRoads)
            // Not far beyond the picture: there is nothing to see out there.
            map.cameraZoomRange = MKMapView.CameraZoomRange(maxCenterCoordinateDistance: 450_000)
            map.cameraBoundary = MKMapView.CameraBoundary(coordinateRegion:
                MKCoordinateRegion(center: centre, latitudinalMeters: 150_000, longitudinalMeters: 150_000))
            let pin = MKPointAnnotation()
            pin.coordinate = centre
            map.addAnnotation(pin)
        }
        if coordinator.renderer == nil {
            // The map asks for the renderer later; hold the picture until then.
            if let overlay = map.overlays.first {
                let waiting = RadarRenderer(overlay: overlay)
                waiting.image = image
                coordinator.renderer = waiting
            }
        } else if coordinator.renderer?.image !== image {
            coordinator.renderer?.image = image
            coordinator.renderer?.setNeedsDisplay()
        }
    }
}
