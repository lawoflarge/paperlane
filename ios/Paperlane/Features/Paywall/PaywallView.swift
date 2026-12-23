import SwiftUI

/// "Ledger" paywall — a letterpress receipt: serif headline, a hairline-ruled
/// feature ledger, the one-time price set large, and an ink-press "Go Pro" CTA.
/// One-time purchase, no subscription.
struct PaywallView: View {
    @Environment(IAPManager.self) private var iap
    @Environment(\.dismiss) private var dismiss
    @State private var notice: IAPManager.Notice?

    private let features: [(icon: String, text: LocalizedStringKey)] = [
        ("text.viewfinder", "Export text to .txt & Word (.docx)"),
        ("arrow.down.right.and.arrow.up.left", "Compress PDFs to email-friendly size"),
        ("doc.on.doc", "Merge separate PDFs into one file"),
        ("photo", "Export the first page as JPG or PNG"),
        ("lock", "Password-protect your PDFs")
    ]

    var body: some View {
        ZStack {
            PaperTheme.surface.ignoresSafeArea().paperGrain()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(PaperTheme.inkTertiary)
                    }
                    .accessibilityLabel("Close")
                }
                .padding([.top, .trailing], 16)

                ScrollView {
                    VStack(spacing: 24) {
                        header
                        ledger
                        priceBlock
                        cta
                        Button("Restore Purchases") { Task { notice = await iap.perform(.restore) } }
                            .font(.system(size: 15, weight: .medium))
                            .tint(PaperTheme.inkSecondary)
                            .disabled(iap.purchaseInFlight)
                        legal
                    }
                    .padding(24)
                }
            }
        }
        .onChange(of: iap.isPro) { _, isPro in if isPro { dismiss() } }
        .alert(item: $notice) { Alert(title: Text("Paperlane Pro"), message: Text($0.message)) }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Text("Paperlane Pro")
                .font(.serif(34, .bold))
                .foregroundStyle(PaperTheme.inkPrimary)
            Text("Unlock the full toolkit. Pay once, keep it forever.")
                .font(.system(size: 16))
                .foregroundStyle(PaperTheme.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var ledger: some View {
        VStack(spacing: 0) {
            ForEach(features, id: \.icon) { feature in
                HStack(spacing: 14) {
                    Image(systemName: feature.icon)
                        .font(.system(size: 17))
                        .foregroundStyle(PaperTheme.accent)
                        .frame(width: 26)
                        .accessibilityHidden(true)
                    Text(feature.text)
                        .font(.system(size: 16))
                        .foregroundStyle(PaperTheme.inkPrimary)
                    Spacer()
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PaperTheme.successLedger)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 14)
                Rectangle().fill(PaperTheme.separator).frame(height: 0.5)
            }
        }
        .padding(.horizontal, 18)
        .background(PaperTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(PaperTheme.cardEdge, lineWidth: 0.5))
    }

    private var priceBlock: some View {
        VStack(spacing: 2) {
            if let price = iap.displayPrice {
                Text(price)
                    .font(.serif(40, .bold))
                    .foregroundStyle(PaperTheme.inkPrimary)
            } else if iap.activity != .checkPrice {
                Text("Price unavailable")
                    .font(.headline)
                    .foregroundStyle(PaperTheme.inkPrimary)
            }
            Text("one-time purchase")
                .font(.system(size: 13, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(PaperTheme.inkSecondary)
        }
    }

    private var cta: some View {
        let action = iap.primaryAction
        return Button {
            Task { notice = await iap.perform(action) }
        } label: {
            HStack(spacing: 10) {
                if iap.purchaseInFlight { ProgressView().tint(PaperTheme.scanButtonGlyph) }
                switch iap.activity {
                case .checkPrice: Text("Checking price…")
                case .purchase: Text("Processing…")
                case .restore: Text("Restoring purchases…")
                case nil:
                    if action == .checkPrice { Text("Check price") } else { Text("Go Pro") }
                }
            }
            .font(.system(size: 19, weight: .semibold, design: .rounded))
            .foregroundStyle(PaperTheme.scanButtonGlyph)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(PaperTheme.accent))
        }
        .buttonStyle(InkPressButtonStyle())
        .disabled(iap.purchaseInFlight)
    }

    private var legal: some View {
        VStack(spacing: 6) {
            Text("One-time purchase. No subscription, ever.")
                .font(.system(size: 13))
                .foregroundStyle(PaperTheme.inkSecondary)
            HStack(spacing: 16) {
                Link("Terms", destination: URL(string: "https://getpaperlane.vercel.app/terms")!)
                Link("Privacy", destination: URL(string: "https://getpaperlane.vercel.app/privacy")!)
            }
            .font(.system(size: 13, weight: .medium))
            .tint(PaperTheme.accent)
        }
        .padding(.top, 4)
    }
}
