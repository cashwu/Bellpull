import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

public enum ImageModificationCommand: String, Sendable, CaseIterable {
    case horizontal = "flip-horizontally", vertical = "flip-vertically", rotate, convert, resize, scale, pad
    case filter = "apply-filter", optimize, create = "create-image", strip = "strip-exif"
    case background = "remove-bg", alpha = "remove-alpha"

    public enum Failure: Error, Equatable { case invalid, unsupported, decoding, multiple, subject, tool, encoding }

    public static func angle(_ expression: String) throws -> Double {
        guard expression.utf8.count <= 128 else { throw Failure.invalid }
        var rest = expression.lowercased().replacing("pi", with: "π")[...]
        func take(_ c: Character) -> Bool {
            rest = rest.drop(while: { $0.isWhitespace })
            guard rest.first == c else { return false }
            rest.removeFirst()
            return true
        }
        func value() throws -> Double {
            if take("-") { return try -value() }
            if take("+") { return try value() }
            if take("π") { return .pi }
            if take("(") {
                let v = try sum()
                guard take(")") else { throw Failure.invalid }
                return v
            }
            let digits = rest.prefix { $0.isNumber || $0 == "." }
            guard let v = Double(digits) else { throw Failure.invalid }
            rest = rest.dropFirst(digits.count)
            return v
        }
        func term() throws -> Double {
            var v = try value()
            while true {
                if take("*") { v *= try value() }
                else if take("/") { v /= try value() }
                else { return v }
            }
        }
        func sum() throws -> Double {
            var v = try term()
            while true {
                if take("+") { v += try term() }
                else if take("-") { v -= try term() }
                else { return v }
            }
        }
        let result = try sum()
        guard rest.isEmpty, result.isFinite else { throw Failure.invalid }
        return result
    }

    private static func color(_ text: String) throws -> CIColor {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var hex = namedColors[trimmed.lowercased()] ?? (trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed)
        if hex.isEmpty && trimmed.isEmpty { hex = "FFFFFF" }
        if hex.count == 3 { hex = hex.map { String(repeating: String($0), count: 2) }.joined() }
        if hex.count == 6 { hex += "FF" }
        guard hex.count == 8, hex.allSatisfy(\.isHexDigit), let rgb = Int(hex, radix: 16) else { throw Failure.invalid }
        func channel(_ shift: Int) -> CGFloat { CGFloat((rgb >> shift) & 255) / 255 }
        return CIColor(red: channel(24), green: channel(16), blue: channel(8), alpha: channel(0))
    }

    private static func validate(_ w: CGFloat, _ h: CGFloat) throws {
        guard w >= 1, h >= 1, w <= 32768, h <= 32768, w * h <= 100_000_000 else { throw Failure.invalid }
    }

    // ImageIO can return a partially filled image with a complete status for truncated containers.
    private static func checkContainer(_ data: Data) throws {
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            func word(_ offset: Int) -> Int {
                Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian)
            }
            if bytes.starts(with: [0xff, 0xd8]) {
                // Skip length-delimited headers, including any embedded JPEG thumbnail.
                var offset = 2
                while offset < bytes.count {
                    guard bytes[offset] == 0xff else { throw Failure.decoding }
                    while offset < bytes.count && bytes[offset] == 0xff { offset += 1 }
                    guard bytes.count - offset >= 3 else { throw Failure.decoding }
                    let marker = bytes[offset]
                    offset += 1
                    let size = Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self).bigEndian)
                    guard size >= 2, size <= bytes.count - offset else { throw Failure.decoding }
                    offset += size
                    if marker == 0xda {
                        guard data.range(of: Data([0xff, 0xd9]), options: .backwards,
                                         in: (data.startIndex + offset)..<data.endIndex) != nil else { throw Failure.decoding }
                        return
                    }
                }
                throw Failure.decoding
            } else if bytes.starts(with: [0x42, 0x4d]) {
                guard bytes.count >= 6, bytes.loadUnaligned(fromByteOffset: 2, as: UInt32.self).littleEndian <= bytes.count
                else { throw Failure.decoding }
            } else if bytes.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) {
                var offset = 8
                while bytes.count - offset >= 12 {
                    let size = word(offset)
                    guard size <= bytes.count - offset - 12 else { throw Failure.decoding }
                    if word(offset + 4) == 0x49454e44, size == 0 { return } // IEND
                    offset += 12 + size
                }
                throw Failure.decoding
            } else if bytes.starts(with: "icns".utf8) {
                guard bytes.count >= 8, word(4) >= 8, word(4) <= bytes.count else { throw Failure.decoding }
            } else if bytes.starts(with: [0, 0, 1, 0]) {
                guard bytes.count >= 6 else { throw Failure.decoding }
                let count = Int(bytes.loadUnaligned(fromByteOffset: 4, as: UInt16.self).littleEndian)
                guard count > 0, count <= (bytes.count - 6) / 16 else { throw Failure.decoding }
                for index in 0..<count {
                    let entry = 6 + index * 16
                    let size = Int(bytes.loadUnaligned(fromByteOffset: entry + 8, as: UInt32.self).littleEndian)
                    let offset = Int(bytes.loadUnaligned(fromByteOffset: entry + 12, as: UInt32.self).littleEndian)
                    guard size > 0, offset >= 6 + count * 16, size <= bytes.count - offset else { throw Failure.decoding }
                }
            } else if bytes.count >= 8, ["ftyp", "JXL ", "jP  "].contains(String(decoding: bytes[4..<8], as: UTF8.self)) {
                var offset = 0
                var needsFinalSegment = false
                while offset < bytes.count {
                    let remaining = bytes.count - offset
                    guard remaining >= 8 else { throw Failure.decoding }
                    var size = word(offset)
                    if size == 0 { size = remaining } // Box extends to EOF.
                    if size == 1 {
                        guard remaining >= 16 else { throw Failure.decoding }
                        let large = bytes.loadUnaligned(fromByteOffset: offset + 8, as: UInt64.self).bigEndian
                        guard large >= 16, large <= remaining else { throw Failure.decoding }
                        size = Int(large)
                    }
                    guard size >= 8, size <= remaining else { throw Failure.decoding }
                    // The high bit of a jxlp sequence number marks the final codestream segment.
                    if word(offset + 4) == 0x6a786c70 {
                        let header = word(offset) == 1 ? 16 : 8
                        guard size >= header + 4 else { throw Failure.decoding }
                        needsFinalSegment = word(offset + header) & 0x80000000 == 0
                    }
                    // A JP2 codestream box can extend to EOF without declaring its byte count.
                    if word(offset + 4) == 0x6a703263 {
                        guard size >= 10, bytes[offset + size - 2] == 0xff, bytes[offset + size - 1] == 0xd9
                        else { throw Failure.decoding }
                    }
                    offset += size
                }
                guard !needsFinalSegment else { throw Failure.decoding }
            }
        }
    }

    public static func rasterPDF(_ data: Data) throws -> CGImage {
        guard data.reversed().drop(while: { [0, 9, 10, 12, 13, 32].contains($0) }).starts(with: "FOE%%".utf8),
              let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
              document.numberOfPages > 0 else { throw Failure.decoding }
        guard document.numberOfPages == 1 else { throw Failure.multiple }
        guard let page = document.page(at: 1) else { throw Failure.decoding }
        let box = page.getBoxRect(.cropBox)
        let swap = page.rotationAngle % 180 != 0
        let rect = CGRect(x: 0, y: 0, width: swap ? box.height : box.width, height: swap ? box.width : box.height).integral
        try validate(rect.width, rect.height)
        guard let context = CGContext(data: nil, width: Int(rect.width), height: Int(rect.height), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure.encoding }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(rect)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw Failure.encoding }
        return image
    }

    public func render(_ data: Data, arguments args: [String: String]) throws -> CGImage {
        try Task.checkCancellation()
        var image: CIImage
        if self == .create {
            image = try Self.pattern(args)
        } else if data.starts(with: Data("%PDF-".utf8)) {
            image = CIImage(cgImage: try Self.rasterPDF(data))
        } else {
            try Self.checkContainer(data)
            guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { throw Failure.decoding }
            guard CGImageSourceGetCount(source) == 1 else { throw Failure.multiple }
            guard let meta = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = meta[kCGImagePropertyPixelWidth] as? Int, let h = meta[kCGImagePropertyPixelHeight] as? Int
            else { throw Failure.decoding }
            try Self.validate(CGFloat(w), CGFloat(h))
            let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            guard let decoded = CGImageSourceCreateImageAtIndex(source, 0, options),
                  CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { throw Failure.decoding }
            let orientation = meta[kCGImagePropertyOrientation] as? Int32 ?? 1
            image = CIImage(cgImage: decoded).oriented(forExifOrientation: orientation)
        }
        let bounds = image.extent
        let width = bounds.width, height = bounds.height
        func fill(_ hex: String, _ rect: CGRect) throws -> CIImage {
            CIImage(color: try Self.color(hex)).cropped(to: rect)
        }
        switch self {
        case .horizontal: image = image.oriented(.upMirrored)
        case .vertical: image = image.oriented(.downMirrored)
        case .rotate:
            let angle = try Self.angle(args["angle"] ?? "")
            let radians = args["rotationUnit"] == "radians" ? angle : angle.truncatingRemainder(dividingBy: 360) * .pi / 180
            image = image.transformed(by: CGAffineTransform(rotationAngle: -radians))
            let frame = image.extent
            image = image.transformed(by: .init(translationX: -frame.minX, y: -frame.minY))
                .cropped(to: CGRect(x: 0, y: 0, width: ceil(frame.width - 0.000001), height: ceil(frame.height - 0.000001)))
        case .resize, .scale:
            var w: CGFloat, h: CGFloat
            if self == .scale {
                guard let factor = Double(args["scaleFactor"] ?? "") else { throw Failure.invalid }
                w = (width * factor).rounded()
                h = (height * factor).rounded()
            } else {
                func dimension(_ key: String) throws -> CGFloat? {
                    guard let text = args[key], !text.isEmpty else { return nil }
                    guard let n = Int(text), n > 0 else { throw Failure.invalid }
                    return CGFloat(n)
                }
                let x = try dimension("width"), y = try dimension("height")
                guard x != nil || y != nil else { throw Failure.invalid }
                w = x ?? (width * (y ?? height) / height).rounded()
                h = y ?? (height * w / width).rounded()
            }
            try Self.validate(w, h)
            image = image.transformed(by: .init(scaleX: w / width, y: h / height), highQualityDownsample: true)
                .cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
        case .pad:
            guard let n = Int(args["amount"] ?? ""), n > 0 else { throw Failure.invalid }
            let size = CGFloat(n)
            try Self.validate(width + size, height + size)
            let frame = CGRect(x: 0, y: 0, width: width + size, height: height + size)
            image = image.transformed(by: .init(translationX: floor(size / 2), y: floor(size / 2)))
                .composited(over: try fill(args["hexcolor"] ?? "FFFFFF", frame))
        case .filter:
            guard let name = args["filter"], Self.filters.contains(where: { $0.id == name }), let filter = CIFilter(name: name) else { throw Failure.invalid }
            filter.setDefaults()
            filter.setValue(image, forKey: kCIInputImageKey)
            if filter.inputKeys.contains(kCIInputCenterKey) {
                filter.setValue(CIVector(x: bounds.midX, y: bounds.midY), forKey: kCIInputCenterKey)
            }
            guard let output = filter.outputImage else { throw Failure.unsupported }
            image = output.cropped(to: bounds)
        case .background:
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(ciImage: image)
            try handler.perform([request])
            guard let result = request.results?.first, !result.allInstances.isEmpty else { throw Failure.subject }
            let mask = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler,
                croppedToInstancesExtent: args["crop"] != "false")
            image = CIImage(cvPixelBuffer: mask)
            if let hex = args["bgcolor"], !hex.isEmpty { image = image.composited(over: try fill(hex, image.extent)) }
        case .alpha: image = image.composited(over: try fill(args["bgcolor"] ?? "FFFFFF", bounds))
        case .convert, .create, .strip, .optimize: break
        }
        try Task.checkCancellation()
        try Self.validate(image.extent.width, image.extent.height)
        guard let result = CIContext().createCGImage(image, from: image.extent) else { throw Failure.encoding }
        if self == .alpha {
            guard let context = CGContext(data: nil, width: result.width, height: result.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { throw Failure.encoding }
            context.draw(result, in: CGRect(x: 0, y: 0, width: result.width, height: result.height))
            guard let opaque = context.makeImage() else { throw Failure.encoding }
            return opaque
        }
        return result
    }

    public static let patterns = [
        "Solid", "Stripes", "Linear Gradient", "Radial Gradient", "Random", "Star Shine", "Lenticular Halo", "Sunbeams", "Checkerboard"
    ]

    private static func pattern(_ args: [String: String]) throws -> CIImage {
        guard let w = Int(args["width"] ?? ""), let h = Int(args["height"] ?? ""),
              let index = patterns.firstIndex(of: args["pattern"] ?? "") else { throw Failure.invalid }
        try validate(CGFloat(w), CGFloat(h))
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        let first = try color(args["color"] ?? "2674DB")
        if index == 0 { return CIImage(color: first).cropped(to: bounds) }
        let names = ["", "CIStripesGenerator", "CILinearGradient", "CIRadialGradient", "CIRandomGenerator",
                     "CIStarShineGenerator", "CILenticularHaloGenerator", "CISunbeamsGenerator", "CICheckerboardGenerator"]
        guard let generator = CIFilter(name: names[index]) else { throw Failure.unsupported }
        generator.setDefaults()
        func set(_ key: String, _ value: Any) {
            if generator.inputKeys.contains(key) { generator.setValue(value, forKey: key) }
        }
        let side = min(bounds.width, bounds.height)
        set("inputHaloRadius", side / 4)
        set("inputHaloWidth", side / 8)
        set("inputRadius", side / 10)
        set("inputCenter", CIVector(x: bounds.midX, y: bounds.midY))
        set("inputColor", first)
        set("inputColor0", first)
        set("inputColor1", try color(args["color2"] ?? "F6C55E"))
        set("inputPoint0", CIVector(x: 0, y: 0))
        set("inputPoint1", CIVector(x: bounds.width, y: bounds.height))
        set("inputRadius1", max(bounds.midX, bounds.midY))
        set("inputWidth", max(1, bounds.width / 12))
        guard let result = generator.outputImage else { throw Failure.encoding }
        return result.cropped(to: bounds).composited(over: CIImage(color: .clear).cropped(to: bounds))
    }

    // Legacy preference vocabulary from RaycastExtensions/sips/source (MIT, © 2021 Raycast).
    private static let namedColors = [
        "aliceblue": "F0F8FFFF", "antiquewhite": "FAEBD7FF", "aqua": "00FFFFFF", "aquamarine": "7FFFD4FF",
        "azure": "F0FFFFFF", "beige": "F5F5DCFF", "bisque": "FFE4C4FF", "black": "000000FF",
        "blanchedalmond": "FFEBCDFF", "blue": "0000FFFF", "blueviolet": "8A2BE2FF", "brown": "A52A2AFF",
        "burlywood": "DEB887FF", "cadetblue": "5F9EA0FF", "chartreuse": "7FFF00FF", "chocolate": "D2691EFF",
        "coral": "FF7F50FF", "cornflowerblue": "6495EDFF", "cornsilk": "FFF8DCFF", "crimson": "DC143CFF",
        "cyan": "00FFFFFF", "darkblue": "00008BFF", "darkcyan": "008B8BFF", "darkgoldenrod": "B8860BFF",
        "darkgray": "A9A9A9FF", "darkgrey": "A9A9A9FF", "darkgreen": "006400FF", "darkkhaki": "BDB76BFF",
        "darkmagenta": "8B008BFF", "darkolivegreen": "556B2FFF", "darkorange": "FF8C00FF", "darkorchid": "9932CCFF",
        "darkred": "8B0000FF", "darksalmon": "E9967AFF", "darkseagreen": "8FBC8FFF", "darkslateblue": "483D8BFF",
        "darkslategray": "2F4F4FFF", "darkslategrey": "2F4F4FFF", "darkturquoise": "00CED1FF", "darkviolet": "9400D3FF",
        "deeppink": "FF1493FF", "deepskyblue": "00BFFFFF", "dimgray": "696969FF", "dimgrey": "696969FF",
        "dodgerblue": "1E90FFFF", "firebrick": "B22222FF", "floralwhite": "FFFAF0FF", "forestgreen": "228B22FF",
        "fuchsia": "FF00FFFF", "gainsboro": "DCDCDCFF", "ghostwhite": "F8F8FFFF", "gold": "FFD700FF",
        "goldenrod": "DAA520FF", "gray": "808080FF", "grey": "808080FF", "green": "008000FF",
        "greenyellow": "ADFF2FFF", "honeydew": "F0FFF0FF", "hotpink": "FF69B4FF", "indianred": "CD5C5CFF",
        "indigo": "4B0082FF", "ivory": "FFFFF0FF", "khaki": "F0E68CFF", "lavender": "E6E6FAFF",
        "lavenderblush": "FFF0F5FF", "lawngreen": "7CFC00FF", "lemonchiffon": "FFFACDFF", "lightblue": "ADD8E6FF",
        "lightcoral": "F08080FF", "lightcyan": "E0FFFFFF", "lightgoldenrodyellow": "FAFAD2FF", "lightgray": "D3D3D3FF",
        "lightgrey": "D3D3D3FF", "lightgreen": "90EE90FF", "lightpink": "FFB6C1FF", "lightsalmon": "FFA07AFF",
        "lightseagreen": "20B2AAFF", "lightskyblue": "87CEFAFF", "lightslategray": "778899FF", "lightslategrey": "778899FF",
        "lightsteelblue": "B0C4DEFF", "lightyellow": "FFFFE0FF", "lime": "00FF00FF", "limegreen": "32CD32FF",
        "linen": "FAF0E6FF", "magenta": "FF00FFFF", "maroon": "800000FF", "mediumaquamarine": "66CDAAFF",
        "mediumblue": "0000CDFF", "mediumorchid": "BA55D3FF", "mediumpurple": "9370D8FF", "mediumseagreen": "3CB371FF",
        "mediumslateblue": "7B68EEFF", "mediumspringgreen": "00FA9AFF", "mediumturquoise": "48D1CCFF", "mediumvioletred": "C71585FF",
        "midnightblue": "191970FF", "mintcream": "F5FFFAFF", "mistyrose": "FFE4E1FF", "moccasin": "FFE4B5FF",
        "navajowhite": "FFDEADFF", "navy": "000080FF", "oldlace": "FDF5E6FF", "olive": "808000FF",
        "olivedrab": "6B8E23FF", "orange": "FFA500FF", "orangered": "FF4500FF", "orchid": "DA70D6FF",
        "palegoldenrod": "EEE8AAFF", "palegreen": "98FB98FF", "paleturquoise": "AFEEEEFF", "palevioletred": "D87093FF",
        "papayawhip": "FFEFD5FF", "peachpuff": "FFDAB9FF", "peru": "CD853FFF", "pink": "FFC0CBFF",
        "plum": "DDA0DDFF", "powderblue": "B0E0E6FF", "purple": "800080FF", "rebeccapurple": "663399FF",
        "red": "FF0000FF", "rosybrown": "BC8F8FFF", "royalblue": "4169E1FF", "saddlebrown": "8B4513FF",
        "salmon": "FA8072FF", "sandybrown": "F4A460FF", "seagreen": "2E8B57FF", "seashell": "FFF5EEFF",
        "sienna": "A0522DFF", "silver": "C0C0C0FF", "skyblue": "87CEEBFF", "slateblue": "6A5ACDFF",
        "slategray": "708090FF", "slategrey": "708090FF", "snow": "FFFAFAFF", "springgreen": "00FF7FFF",
        "steelblue": "4682B4FF", "tan": "D2B48CFF", "teal": "008080FF", "thistle": "D8BFD8FF",
        "tomato": "FF6347FF", "turquoise": "40E0D0FF", "violet": "EE82EEFF", "wheat": "F5DEB3FF",
        "white": "FFFFFFFF", "whitesmoke": "F5F5F5FF", "yellow": "FFFF00FF", "yellowgreen": "9ACD32FF",
    ]

    public static let filters: [(id: String, name: String, category: String)] = [
        ("CIBokehBlur", "Bokeh Blur", "Blur"),
        ("CIBoxBlur", "Box Blur", "Blur"),
        ("CIDiscBlur", "Disc Blur", "Blur"),
        ("CIGaussianBlur", "Gaussian Blur", "Blur"),
        ("CIMedianFilter", "Median", "Blur"),
        ("CIMotionBlur", "Motion Blur", "Blur"),
        ("CINoiseReduction", "Noise Reduction", "Blur"),
        ("CIZoomBlur", "Zoom Blur", "Blur"),
        ("CIPhotoEffectChrome", "Chrome", "Color Effect"),
        ("CIDither", "Dither", "Color Effect"),
        ("CIDocumentEnhancer", "Document Enhancement", "Color Effect"),
        ("CIPhotoEffectFade", "Fade", "Color Effect"),
        ("CIPhotoEffectInstant", "Instant", "Color Effect"),
        ("CIColorInvert", "Invert", "Color Effect"),
        ("CIMaximumComponent", "Maximum Component", "Color Effect"),
        ("CIMinimumComponent", "Minimum Component", "Color Effect"),
        ("CIPhotoEffectMono", "Mono", "Color Effect"),
        ("CIPhotoEffectNoir", "Noir", "Color Effect"),
        ("CIColorPosterize", "Posterize", "Color Effect"),
        ("CIPhotoEffectProcess", "Process", "Color Effect"),
        ("CISepiaTone", "Sepia", "Color Effect"),
        ("CIThermal", "Thermal", "Color Effect"),
        ("CIPhotoEffectTonal", "Tonal", "Color Effect"),
        ("CIPhotoEffectTransfer", "Transfer", "Color Effect"),
        ("CIVignette", "Vignette", "Color Effect"),
        ("CIXRay", "X-Ray", "Color Effect"),
        ("CICircularScreen", "Circular Screen", "Halftone"),
        ("CIDotScreen", "Dot Screen", "Halftone"),
        ("CICMYKHalftone", "CMYK Halftone", "Halftone"),
        ("CIHatchedScreen", "Hatched Screen", "Halftone"),
        ("CILineScreen", "Line Screen", "Halftone"),
        ("CIBumpDistortion", "Bump", "Distortion"),
        ("CICircleSplashDistortion", "Circle Splash", "Distortion"),
        ("CICircularWrap", "Circular Wrap", "Distortion"),
        ("CIDroste", "Droste", "Distortion"),
        ("CIGlassLozenge", "Glass Lozenge", "Distortion"),
        ("CIHoleDistortion", "Hole", "Distortion"),
        ("CILightTunnel", "Light Tunnel", "Distortion"),
        ("CIBumpDistortionLinear", "Linear Bump", "Distortion"),
        ("CIPinchDistortion", "Pinch", "Distortion"),
        ("CITorusLensDistortion", "Torus Lens", "Distortion"),
        ("CITwirlDistortion", "Twirl", "Distortion"),
        ("CIVortexDistortion", "Vortex", "Distortion"),
        ("CISharpenLuminance", "Sharpen Luminance", "Sharpen"),
        ("CIUnsharpMask", "Unsharp Mask", "Sharpen"),
        ("CIBloom", "Bloom", "Style"),
        ("CIComicEffect", "Comic", "Style"),
        ("CICrystallize", "Crystallize", "Style"),
        ("CIDepthOfField", "Depth Of Field", "Style"),
        ("CIEdges", "Edges", "Style"),
        ("CIEdgeWork", "Edge Work", "Style"),
        ("CIGaborGradients", "Gabor Gradients", "Style"),
        ("CIGloom", "Gloom", "Style"),
        ("CIHeightFieldFromMask", "Height Field From Mask", "Style"),
        ("CIHexagonalPixellate", "Hexagonal Pixellate", "Style"),
        ("CILineOverlay", "Line Overlay", "Style"),
        ("CIPixellate", "Pixellate", "Style"),
        ("CIPointillize", "Pointillize", "Style"),
        ("CISpotLight", "Spotlight", "Style"),
        ("CIEightfoldReflectedTile", "Eightfold Reflected Tile", "Tile"),
        ("CIFourfoldReflectedTile", "Fourfold Reflected Tile", "Tile"),
        ("CIFourfoldRotatedTile", "Fourfold Rotated Tile", "Tile"),
        ("CIFourfoldTranslatedTile", "Fourfold Translated Tile", "Tile"),
        ("CIGlideReflectedTile", "Glide Reflected Tile", "Tile"),
        ("CIKaleidoscope", "Kaleidoscope", "Tile"),
        ("CIOpTile", "Op Tile", "Tile"),
        ("CIParallelogramTile", "Parallelogram Tile", "Tile"),
        ("CIPerspectiveTile", "Perspective Tile", "Tile"),
        ("CISixfoldReflectedTile", "Sixfold Reflected Tile", "Tile"),
        ("CISixfoldRotatedTile", "Sixfold Rotated Tile", "Tile"),
        ("CITriangleKaleidoscope", "Triangle Kaleidoscope", "Tile"),
        ("CITriangleTile", "Triangle Tile", "Tile"),
        ("CITwelvefoldReflectedTile", "Twelvefold Reflected Tile", "Tile"),
    ]
}
