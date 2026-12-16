# Paperlane

Paperlane scans documents or turns up to 12 photos at a time into one searchable PDF on iPhone and iPad. The app uses English and requires iOS or iPadOS 17 or later.

Tap **Photos to PDF**, select photos in order, adjust the corners and move or remove pages before saving. To add a photo later, open the saved PDF and choose **Manage pages** and **Add page**. You can search your library for a word recognized on any page.

## Free vs Pro
- **Free with ads** includes camera scanning, photo import, on-device OCR, library search and searchable PDF export without a watermark, account or subscription.
- **Paperlane Pro** removes ads and adds merging separate saved PDFs, text and Word export, JPG and PNG export of the first page only, compression, signing and password protection. The App Store shows the local price for this one-time purchase.

The [browser converter](https://getpaperlane.vercel.app/photos-to-pdf) produces an image-only PDF without uploading your photos. The [searchable PDF guide](https://getpaperlane.vercel.app/searchable-pdf-ocr-iphone) includes two sample files you can compare using the same search.

## Monorepo
- `ios/`: Swift 6 / SwiftUI / iOS 17+ app (xcodegen, Swift Testing). Bundle `de.levinschwab.scanlite`.
- `web/`: Vercel-hosted marketing + legal pages (`getpaperlane.vercel.app`).

Paperlane uses VisionKit (`VNDocumentCameraViewController`), Vision (`VNRecognizeTextRequest`), PDFKit, ImageIO, SwiftData, StoreKit 2, GoogleMobileAds v13. Paperlane processes scans and recognized text on your device without uploading them to its servers. You choose when to share or export a copy. Ads, purchases and optional app recommendations use online services. The recommendation service counts views and opens in aggregate.

## Build
```
cd ios && xcodegen generate && open Paperlane.xcodeproj
```
