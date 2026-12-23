import MapKit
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
        }
        .task(id: radar.frames.first?.date) {
            let data = radar, spot = place
            images = await Task.detached { RadarPicture.images(data, around: spot) }.value
            index = data.frames.lastIndex { $0.date <= .now } ?? 0
        }
        .task(id: isPlaying) {
            while isPlaying, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(350))
                if isPlaying { index = (index + 1) % max(radar.frames.count, 1) }
            }
        }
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
            var pixels = [UInt8](repeating: 0, count: size * size * 4)
            for (i, cell) in cells.enumerated() where cell >= 0 && cell < frame.values.count {
                guard let color = color(Double(frame.values[cell]) * 0.12) else { continue }
                pixels[i * 4] = color.0
                pixels[i * 4 + 1] = color.1
                pixels[i * 4 + 2] = color.2
                pixels[i * 4 + 3] = 255
            }
            guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
            return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                           space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }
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
    var image: CGImage?

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let image else { return }
        let area = rect(for: overlay.boundingMapRect)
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
            let centre = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
            map.removeOverlays(map.overlays)
            map.removeAnnotations(map.annotations)
            map.setRegion(MKCoordinateRegion(center: centre, latitudinalMeters: 120_000, longitudinalMeters: 120_000),
                          animated: false)
            map.addOverlay(RadarOverlay(area: RadarPicture.area(around: place)), level: .aboveRoads)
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
        } else {
            coordinator.renderer?.image = image
            coordinator.renderer?.setNeedsDisplay()
        }
    }
}
