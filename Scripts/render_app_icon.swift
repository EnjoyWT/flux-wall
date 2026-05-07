import AppKit
import SwiftUI

struct FluxWallAppIconView: View {
    var body: some View {
        ZStack {
            Color.clear

            RoundedRectangle(cornerRadius: 224, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.21, green: 0.60, blue: 1.00),
                            Color(red: 0.34, green: 0.37, blue: 1.00),
                            Color(red: 0.53, green: 0.26, blue: 0.94)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(alignment: .topLeading) {
                    Circle()
                        .fill(.white.opacity(0.22))
                        .frame(width: 520, height: 520)
                        .blur(radius: 95)
                        .offset(x: -110, y: -120)
                }
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(Color(red: 0.17, green: 0.22, blue: 0.72).opacity(0.38))
                        .frame(width: 420, height: 420)
                        .blur(radius: 80)
                        .offset(x: 80, y: 100)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 224, style: .continuous)
                        .strokeBorder(.white.opacity(0.12), lineWidth: 2)
                }
                .shadow(color: .black.opacity(0.18), radius: 34, y: 18)
                .padding(52)

            RoundedRectangle(cornerRadius: 170, style: .continuous)
                .fill(.white)
                .overlay {
                    RoundedRectangle(cornerRadius: 170, style: .continuous)
                        .strokeBorder(.white.opacity(0.55), lineWidth: 1.2)
                }
                .frame(width: 456, height: 456)
                .shadow(color: .black.opacity(0.10), radius: 20, y: 10)

            FluxWallInnerGlyph()
                .frame(width: 252, height: 252)
                .offset(y: 6)

            RoundedRectangle(cornerRadius: 224, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.18),
                            .white.opacity(0.04),
                            .black.opacity(0.12)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 7
                )
                .padding(56)
        }
        .frame(width: 1024, height: 1024)
        .drawingGroup()
    }
}

private struct FluxWallInnerGlyph: View {
    private let accent = LinearGradient(
        colors: [
            Color(red: 0.22, green: 0.55, blue: 1.00),
            Color(red: 0.51, green: 0.27, blue: 0.96)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            SparkShape()
                .fill(accent)
                .frame(width: 232, height: 232)

            SparkShape()
                .fill(accent)
                .frame(width: 108, height: 108)
                .offset(y: -28)
        }
    }
}

private struct SparkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.36

        let angles = stride(from: -90.0, to: 270.0, by: 45.0).map { CGFloat($0 * .pi / 180) }
        for (index, angle) in angles.enumerated() {
            let radius = index.isMultiple(of: 2) ? outer : inner
            let point = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )

            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        path.closeSubpath()
        return path
    }
}

guard CommandLine.arguments.count == 2 else {
    fputs("usage: swift Scripts/render_app_icon.swift <output.png>\n", stderr)
    throw ExitCode.failure
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
try await renderIcon(to: outputURL)

@MainActor
func renderIcon(to outputURL: URL) throws {
    let renderer = ImageRenderer(content: FluxWallAppIconView())
    renderer.scale = 1
    renderer.proposedSize = .init(width: 1024, height: 1024)
    renderer.isOpaque = false

    guard let nsImage = renderer.nsImage else {
        fputs("failed to render icon image\n", stderr)
        throw ExitCode.failure
    }

    guard
        let tiff = nsImage.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        fputs("failed to encode icon png\n", stderr)
        throw ExitCode.failure
    }

    try FileManager.default.createDirectory(
        at: outputURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try pngData.write(to: outputURL)
}

private enum ExitCode: Error {
    case failure
}
