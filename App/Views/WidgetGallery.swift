#if DEBUG
import SwiftUI

/// The widgets at their sizes, for the build's screenshots.
struct WidgetGallery: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        let content = WidgetContent(place: store.place?.name ?? "", forecast: store.forecast, date: .now)
        ScrollView {
            VStack(spacing: 16) {
                box(170, 170) { SmallWidgetView(content: content) }
                box(360, 170) { MediumWidgetView(content: content) }
                box(170, 76) { RectangularWidgetView(content: content) }
                box(76, 76) { CircularWidgetView(content: content) }
                InlineWidgetView(content: content)
            }
            .padding()
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .tabBar)
    }

    private func box<V: View>(_ width: CGFloat, _ height: CGFloat, @ViewBuilder _ view: () -> V) -> some View {
        view().padding(height > 100 ? 14 : 4).frame(width: width, height: height)
            .foregroundStyle(Palette.foam)
            .background(LinearGradient(colors: Palette.sky(store.forecast?.current), startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
#endif
