import SwiftUI

/// Settings → Background: every style, showing the weather as it is now.
struct BackgroundView: View {
    @Environment(WeatherStore.self) private var store
    @AppStorage(BackdropStyle.key) private var chosen = BackdropStyle.sky

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 20) {
                ForEach(BackdropStyle.allCases) { button($0) }
            }
            .padding()
            Text("Rain, snow and clouds keep still while Low Power Mode or Reduce Motion is on.")
                .font(.footnote).foregroundStyle(Palette.muted).padding(.horizontal)
        }
        .background(Palette.ink.ignoresSafeArea())
        .navigationTitle("Background")
    }

    private func button(_ style: BackdropStyle) -> some View {
        let isChosen = style == chosen
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { chosen = style } label: {
            VStack(spacing: 6) {
                Color.clear.aspectRatio(0.62, contentMode: .fit)
                    .overlay { GeometryReader { preview(style, width: $0.size.width) } }
                    .clipShape(shape)
                    .overlay { if isChosen { shape.stroke(Palette.sand, lineWidth: 4) } }
                Text(style.name).font(.subheadline.weight(isChosen ? .bold : .regular))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// Drawn at the size of a phone, then made smaller, so that it looks as it will.
    private func preview(_ style: BackdropStyle, width: CGFloat) -> some View {
        let scale = width / 390
        return Backdrop(style: style, current: store.forecast?.current, allowsMotion: false)
            .frame(width: 390, height: 844)
            .overlay(alignment: .top) {
                if let current = store.forecast?.current { CurrentWeather(current: current).padding(.top, 60) }
            }
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: width, height: 844 * scale, alignment: .topLeading)
    }
}

/// The chosen background, keeping still and a little darker, behind the other tabs.
private struct ScreenBackground: ViewModifier {
    @Environment(WeatherStore.self) private var store
    @AppStorage(BackdropStyle.key) private var background = BackdropStyle.sky

    func body(content: Content) -> some View {
        content
            .environment(\.cardColor, background == .plain ? Palette.deep : Palette.glass)
            .background {
                ZStack {
                    if background == .plain {
                        Palette.ink
                    } else {
                        Backdrop(style: background, current: store.forecast?.current, allowsMotion: false)
                        Palette.ink.opacity(0.45)
                    }
                }
                .ignoresSafeArea()
            }
    }
}

extension View {
    func screenBackground() -> some View { modifier(ScreenBackground()) }
}

/// Temperature, what it feels like, and the condition.
struct CurrentWeather: View {
    var current: Forecast.Current
    var day: Forecast.Day?
    /// Of the temperature.
    var size: CGFloat = 104

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                Text("°").hidden()  // Balances the other one, so that the number itself is centred.
                Text(current.temperature.degrees)
            }
            .font(.system(size: size, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.5)
            Text("Feels \(current.feelsLike.degrees)")
                .font(.system(.title2, design: .rounded, weight: .semibold)).opacity(0.88)
            Text(Conditions.text(current.code))
                .font(.system(.title, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
                .padding(.top, 4)
            if let day {
                Text("High \(day.high.degrees) · Low \(day.low.degrees)")
                    .font(.system(.headline, design: .rounded))
            }
        }
        .frame(maxWidth: .infinity)
        .shadow(color: .black.opacity(0.35), radius: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(current.temperature.degrees), feels like \(current.feelsLike.degrees), \(Conditions.text(current.code))"
            + (day.map { ", high \($0.high.degrees), low \($0.low.degrees)" } ?? ""))
    }
}
