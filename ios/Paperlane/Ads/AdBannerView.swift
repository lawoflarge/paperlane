import SwiftUI
import GoogleMobileAds
import UIKit

struct AdBannerView: View {
    static let testBannerUnit = "ca-app-pub-3940256099942544/2934735716"        // Google test
    static let releaseBannerUnit = "ca-app-pub-6563643868702361/9971076515"
    @State private var width: CGFloat = 0
    let onInteraction: () -> Void

    var body: some View {
        let size = width > 0 ? currentOrientationAnchoredAdaptiveBanner(width: width) : nil
        // Measure the available space independently of the UIKit banner's intrinsic width.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: size?.size.height ?? 0)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width.rounded(.down)
            } action: { width = $0 }
            .overlay {
                if let size {
                    BannerViewContainer(adSize: size, onInteraction: onInteraction)
                        .frame(width: width, height: size.size.height)
                }
            }
            .clipped()
    }
}
private struct BannerViewContainer: UIViewRepresentable {
    let adSize: AdSize
    let onInteraction: () -> Void

    @MainActor
    final class Coordinator: NSObject, BannerViewDelegate {
        var onInteraction: (() -> Void)?

        func bannerViewDidRecordClick(_ bannerView: BannerView) { onInteraction?() }
        func bannerViewWillPresentScreen(_ bannerView: BannerView) { onInteraction?() }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> BannerView {
        #if DEBUG
        let unit = AdBannerView.testBannerUnit
        #else
        let unit = AdBannerView.releaseBannerUnit
        #endif
        let banner = BannerView(adSize: adSize); banner.adUnitID = unit
        context.coordinator.onInteraction = onInteraction
        banner.delegate = context.coordinator
        banner.rootViewController = Self.keyWindowRoot(); banner.load(Request()); return banner
    }
    func updateUIView(_ banner: BannerView, context: Context) {
        context.coordinator.onInteraction = onInteraction
        guard banner.adSize.size != adSize.size else { return }
        banner.adSize = adSize; banner.load(Request())
    }
    static func keyWindowRoot() -> UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first(where: { $0.isKeyWindow })?.rootViewController
    }
}
