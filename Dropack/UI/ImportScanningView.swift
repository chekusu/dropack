import SwiftUI
import UIKit

/// The received/import grids share one column layout, so tiles drawn while a
/// folder is being opened keep their places when the import grid replaces them.
enum ImportGridLayout {
    static func columns(dynamicTypeSize: DynamicTypeSize, horizontalSizeClass: UserInterfaceSizeClass?) -> [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 160 : horizontalSizeClass == .regular ? 150 : 94,
                            maximum: 180), spacing: 8)]
    }
}

/// A grey tile with a soft highlight sweeping across it, standing in for a
/// thumbnail that is still loading. Reduce Motion keeps it still.
struct SkeletonFill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var sweeping = false

    var body: some View {
        Color(uiColor: .tertiarySystemFill)
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        LinearGradient(colors: [.clear, .white.opacity(colorScheme == .dark ? 0.08 : 0.45), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geometry.size.width * 0.8)
                            .offset(x: geometry.size.width * (sweeping ? 1 : -0.8))
                    }
                }
            }
            .clipped()
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.15).repeatForever(autoreverses: false)) { sweeping = true }
            }
            .accessibilityHidden(true)
    }
}

struct SkeletonTile: View {
    var cornerRadius: CGFloat = 14
    var body: some View {
        SkeletonFill()
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// Shown while a source is opened. Folder files appear as soon as they are
/// listed and each tile draws its own thumbnail; shimmering tiles stand in for
/// files still being listed. Archives show the same skeleton with a count.
struct ImportScanningView: View {
    @ObservedObject private var localizationPreferences = AppPreferences.shared
    @ObservedObject var controller: ImportController
    @ObservedObject var activity: ImportActivity
    /// Off when an existing import is only being reconciled; its own grid follows.
    var showsFoundItems = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var items: [ImportItem] { showsFoundItems ? activity.scanItems : [] }
    private var foundCount: Int { showsFoundItems ? max(items.count, controller.scannedCount) : 0 }
    private var listing: Bool { activity.currentStage == "扫描文件" || activity.currentStage.isEmpty }
    private var placeholders: Int {
        if items.isEmpty { return 15 }
        return listing ? 6 : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L10n.tr(activity.currentStage.isEmpty ? "正在读取文件…" : activity.currentStage))
                        .font(.subheadline.weight(.semibold))
                }
                if foundCount > 0 {
                    Text(L10n.tr("已找到 %@ 项", String(foundCount)))
                        .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("importScanningCount")
                }
            }
            LazyVGrid(columns: ImportGridLayout.columns(dynamicTypeSize: dynamicTypeSize,
                                                        horizontalSizeClass: horizontalSizeClass), spacing: 8) {
                ForEach(items) { item in
                    ScanItemThumbnail(controller: controller, item: item)
                }
                ForEach(0..<placeholders, id: \.self) { _ in SkeletonTile() }
            }
            .animation(.easeOut(duration: 0.2), value: items.count)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("importScanning")
    }
}

/// One listed file. Its thumbnail fades in the moment it is drawn.
private struct ScanItemThumbnail: View {
    let controller: ImportController
    let item: ImportItem
    @State private var image: UIImage?
    @State private var finished = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .transition(.opacity)
                } else if finished {
                    RelayTheme.paleAccent
                    Image(systemName: item.kind == .video ? "video.fill" : "photo.fill")
                        .font(.title2).foregroundStyle(RelayTheme.accent.opacity(0.5))
                } else {
                    SkeletonFill()
                }
                if item.kind == .video, image != nil {
                    Image(systemName: "video.fill")
                        .font(.caption2).foregroundStyle(.white).padding(7)
                        .background(.black.opacity(0.4), in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(6)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((item.relativePath as NSString).lastPathComponent)
        .task(id: item.id) {
            guard image == nil else { return }
            let url = await controller.loadScanThumbnail(item)
            guard !Task.isCancelled else { return }
            if let url, let loaded = UIImage(contentsOfFile: url.path) {
                withAnimation(.easeOut(duration: 0.25)) { image = loaded }
            }
            finished = true
        }
    }
}
