// SPDX-License-Identifier: GPL-3.0-only
//
//  Skins.swift
//  卡面图片生成：按卡里现有的文件集生成同尺寸的 PNG / PDF。
//  1536×969（@3x）、1024×646（@2x）、512×323（1x）三种尺寸，PDF 用 @3x 尺寸。
//

import UIKit

enum Skins {
    static let cardSize = CGSize(width: 1536, height: 969)

    static func normalize(_ image: UIImage, maxDimension: CGFloat = 2560) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return fixedOrientation(image) }

        let scale = maxDimension / longest
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        return pngImage(from: image, size: target)
    }

    /// 把 EXIF 方向烘焙进像素，避免 renderer 里画歪。
    static func fixedOrientation(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        return pngImage(from: image, size: image.size)
    }

    /// 等比填满目标尺寸（会裁切），输出不透明 PNG 图片。
    static func pngImage(from image: UIImage, size: CGSize) -> UIImage {
        guard image.size.width > 0, image.size.height > 0, size.width > 0, size.height > 0 else { return image }
        let scale = max(size.width / image.size.width, size.height / image.size.height)
        let scaled = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let origin = CGPoint(x: (size.width - scaled.width) / 2,
                             y: (size.height - scaled.height) / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: origin, size: scaled))
        }
    }

    static func png(from image: UIImage, size: CGSize) -> Data? {
        pngImage(from: image, size: size).pngData()
    }

    /// Renders the exact visible region from an interactive aspect-fill crop viewport.
    /// `image` should already be orientation-normalized (`.up`).
    static func cropAndRender(_ image: UIImage, zoom: CGFloat, offset: CGSize,
                              viewportSize: CGSize, outputSize: CGSize = cardSize) -> Data? {
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0,
              viewportSize.width > 0, viewportSize.height > 0,
              outputSize.width > 0, outputSize.height > 0 else {
            return png(from: image, size: outputSize)
        }
        let baseScale = max(viewportSize.width / imgSize.width, viewportSize.height / imgSize.height)
        let displayed = CGSize(width: imgSize.width * baseScale * zoom,
                               height: imgSize.height * baseScale * zoom)
        let ratioX = outputSize.width / viewportSize.width
        let ratioY = outputSize.height / viewportSize.height
        let drawSize = CGSize(width: displayed.width * ratioX, height: displayed.height * ratioY)
        let drawOrigin = CGPoint(
            x: ((viewportSize.width - displayed.width) / 2 + offset.width) * ratioX,
            y: ((viewportSize.height - displayed.height) / 2 + offset.height) * ratioY
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: outputSize, format: format).image { _ in
            image.draw(in: CGRect(origin: drawOrigin, size: drawSize))
        }.pngData()
    }

    static func pdf(from image: UIImage, size: CGSize = cardSize) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size), format: format)
        return renderer.pdfData { ctx in
            ctx.beginPage()
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// 读卡面：可能是 PNG，也可能是 PDF（八达通这类只有 PDF 的卡）。
    static func image(fromArt data: Data) -> UIImage? {
        if let image = UIImage(data: data) { return image }
        guard let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider),
              let page = document.page(at: 1) else { return nil }
        let rect = page.getBoxRect(.mediaBox)
        guard rect.width > 0, rect.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.translateBy(x: 0, y: rect.height)
            cg.scaleBy(x: 1, y: -1)
            cg.drawPDFPage(page)
        }
    }

    /// 列表缩略图：不占太多内存。
    static func thumbnail(fromImage image: UIImage, maxDimension: CGFloat = 480) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        return png(from: image, size: target)
    }

    /// 自检用的测试图：渐变 + 斜纹 + 文字，方便一眼看出钱包里换没换。
    static func testImage(label: String = "CARD FACE TEST") -> UIImage {
        let size = cardSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let colors = [
                UIColor(red: 0.05, green: 0.09, blue: 0.12, alpha: 1).cgColor,
                UIColor(red: 0.10, green: 0.55, blue: 0.50, alpha: 1).cgColor,
                UIColor(red: 0.18, green: 0.83, blue: 0.66, alpha: 1).cgColor,
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors, locations: [0, 0.55, 1]) {
                cg.drawLinearGradient(gradient, start: .zero,
                                      end: CGPoint(x: size.width, y: size.height), options: [])
            }
            cg.saveGState()
            cg.setFillColor(UIColor.white.withAlphaComponent(0.08).cgColor)
            cg.rotate(by: -.pi / 7)
            for i in -8..<20 {
                cg.fill(CGRect(x: CGFloat(i) * 150, y: -400, width: 54, height: 2000))
            }
            cg.restoreGState()

            let title = "CARD FACE" as NSString
            let sub = label as NSString
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 132, weight: .heavy),
                .foregroundColor: UIColor.white,
                .kern: 6,
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 38, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.8),
                .kern: 4,
            ]
            title.draw(at: CGPoint(x: 96, y: size.height - 300), withAttributes: titleAttrs)
            sub.draw(at: CGPoint(x: 100, y: size.height - 130), withAttributes: subAttrs)
        }
    }
}
