// Copyright 2026 Link Dupont
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import SwiftUI

private let zoomRange: ClosedRange<CGFloat> = 0.1...5.0
private let zoomStep: CGFloat = 0.25

struct PhotoDetailView: View {
    let photos: [PhotoItem]
    @Binding var isPresented: Bool
    @Binding var showInfo: Bool
    @Binding var scrolledPhotoID: PhotoItem.ID?
    @Binding var chromeVisible: Bool
    let slideshowMode: Bool
    var onFindSimilar: ((String) -> Void)?
    @EnvironmentObject var favoritesManager: FavoritesManager
    @EnvironmentObject var collectionManager: CollectionManager

    @State private var displayOrder: [PhotoItem]
    @State private var currentImage: NSImage?
    @State private var scale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var chromeHideTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool
    @State private var viewSize: CGSize = .zero

    @State private var isPlaying = true
    @State private var speed: Double = 7.0
    @State private var shuffle = false
    @State private var slideshowTask: Task<Void, Never>?

    private var interval: TimeInterval { 11.0 - speed }

    private var detailCurrentPhoto: PhotoItem? {
        guard let id = scrolledPhotoID else { return nil }
        return displayOrder.first { $0.id == id }
    }

    private var actualSizeScale: CGFloat {
        guard let image = currentImage,
              viewSize.width > 0, viewSize.height > 0 else { return 1.0 }
        let imageSize: CGSize
        if let representation = image.representations.first {
            imageSize = CGSize(width: representation.pixelsWide, height: representation.pixelsHigh)
        } else {
            imageSize = image.size
        }
        guard imageSize.width > 0, imageSize.height > 0 else { return 1.0 }
        let fitScale = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        return fitScale > 0 ? 1.0 / fitScale : 1.0
    }

    private var minimumZoomScale: CGFloat {
        min(zoomRange.lowerBound, actualSizeScale)
    }

    private var maximumZoomScale: CGFloat {
        max(zoomRange.upperBound, actualSizeScale)
    }

    init(
        photos: [PhotoItem],
        isPresented: Binding<Bool>,
        showInfo: Binding<Bool>,
        scrolledPhotoID: Binding<PhotoItem.ID?>,
        chromeVisible: Binding<Bool>,
        slideshowMode: Bool = false,
        onFindSimilar: ((String) -> Void)? = nil
    ) {
        self.photos = photos
        self._isPresented = isPresented
        self._showInfo = showInfo
        self._scrolledPhotoID = scrolledPhotoID
        self._chromeVisible = chromeVisible
        self.slideshowMode = slideshowMode
        self.onFindSimilar = onFindSimilar
        self._displayOrder = State(initialValue: photos)
    }

    private var currentIndex: Int {
        displayOrder.firstIndex(where: { $0.id == scrolledPhotoID }) ?? 0
    }

    private var currentPhoto: PhotoItem {
        let index = currentIndex
        guard index >= 0, index < displayOrder.count else {
            return photos[0]
        }
        return displayOrder[index]
    }

    var body: some View {
        ZStack {
            imageArea
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { viewSize = $0 }

            if slideshowMode {
                slideshowOverlay
                    .opacity(chromeVisible ? 1 : 0)
                    .ignoresSafeArea()
            } else {
                detailOverlay
                    .opacity(chromeVisible ? 1 : 0)
            }

            if showInfo && !slideshowMode {
                infoPanel
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .toolbar {
            if !slideshowMode {
                ToolbarItemGroup(placement: .secondaryAction) {
                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            scale = max(minimumZoomScale, scale - zoomStep)
                        }
                    } label: {
                        Label("Zoom Out", systemImage: "minus.magnifyingglass")
                    }
                    .help("Zoom Out")

                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            scale = actualSizeScale
                            offset = .zero
                        }
                    } label: {
                        Label("Actual Size", systemImage: "1.magnifyingglass")
                    }
                    .help("Display at actual size")

                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            scale = min(maximumZoomScale, scale + zoomStep)
                        }
                    } label: {
                        Label("Zoom In", systemImage: "plus.magnifyingglass")
                    }
                    .help("Zoom In")

                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            scale = 1.0
                            offset = .zero
                        }
                    } label: {
                        Label("Scale to Fit", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    .help("Scale to Fit")
                }

                if let photo = detailCurrentPhoto {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                favoritesManager.toggleFavorite(photo)
                            }
                        } label: {
                            Label("Favorite", systemImage: favoritesManager.isFavorite(photo) ? "heart.fill" : "heart")
                                .foregroundStyle(favoritesManager.isFavorite(photo) ? .pink : .primary)
                        }
                        .help("Favorite")

                        if let collection = collectionManager.selectedCollection {
                            Button {
                                collectionManager.setCoverImageID(photo.id, forCollectionID: collection.id)
                            } label: {
                                Label("Cover Image", systemImage: "photo")
                            }
                            .disabled(collection.coverImageID == photo.id)
                            .help("Cover Image")
                        }

                        ShareButton(url: photo.url)
                            .frame(width: 28, height: 22)
                            .help("Share")

                        Button {
                            showInfo.toggle()
                        } label: {
                            Label("Info", systemImage: showInfo ? "info.circle.fill" : "info.circle")
                        }
                        .help("Info")
                    }
                }
            }
        }
        .background(.background)
        .onContinuousHover { phase in
            switch phase {
            case .active:
                resetChromeTimer()
            case .ended:
                break
            }
        }
        .onAppear {
            isFocused = true
            loadCurrentImage()
            resetChromeTimer()
            if slideshowMode {
                restartTimer()
            }
        }
        .onDisappear {
            slideshowTask?.cancel()
            chromeHideTask?.cancel()
        }
        .onChange(of: scrolledPhotoID) {
            offset = .zero
            loadCurrentImage()
        }
        .onKeyPress(.leftArrow) {
            navigatePrevious()
            return .handled
        }
        .onKeyPress(.rightArrow) {
            navigateNext()
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        .onKeyPress(.space) {
            if slideshowMode {
                togglePlayback()
            } else {
                showInfo.toggle()
            }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "f")) { _ in
            favoritesManager.toggleFavorite(currentPhoto)
            return .handled
        }
    }

    // MARK: - Image Area

    private var imageArea: some View {
        PhotoPageView(
            photo: currentPhoto,
            scale: $scale,
            offset: $offset,
            minScale: minimumZoomScale,
            maxScale: maximumZoomScale
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Detail Overlay

    private var detailOverlay: some View {
        ZStack {
            VStack {
                HStack {
                    if onFindSimilar != nil {
                        OverlayCircleButton(systemImage: "sparkle.magnifyingglass") {
                            onFindSimilar?(currentPhoto.id)
                        }
                        .help("Find Similar")
                    }
                    Spacer()
                    OverlayCircleButton(systemImage: "xmark") {
                        dismiss()
                    }
                }
                .padding(.horizontal, 20)
                Spacer()
            }

            HStack {
                OverlayCircleButton(systemImage: "chevron.left") {
                    navigatePrevious()
                }
                .opacity(currentIndex > 0 ? 1 : 0.3)
                .disabled(currentIndex == 0)
                .padding(.leading, 20)

                Spacer()

                OverlayCircleButton(systemImage: "chevron.right") {
                    navigateNext()
                }
                .opacity(currentIndex < displayOrder.count - 1 ? 1 : 0.3)
                .disabled(currentIndex >= displayOrder.count - 1)
                .padding(.trailing, 20)
            }

        }
    }

    // MARK: - Slideshow Overlay

    private let foregroundOpacity = 0.6

    private var slideshowOverlay: some View {
        VStack {
            HStack {
                Spacer()
                OverlayCircleButton(systemImage: "xmark") {
                    dismiss()
                }
                .padding(20)
            }

            Spacer()

            VStack(spacing: 16) {
                if displayOrder.count <= 40 {
                    HStack(spacing: 4) {
                        ForEach(0..<displayOrder.count, id: \.self) { index in
                            Capsule()
                                .fill(index == currentIndex ? Color.white : Color.white.opacity(0.3))
                                .frame(height: 3)
                        }
                    }
                    .padding(.horizontal, 20)
                } else {
                    Text("\(currentIndex + 1) / \(displayOrder.count)")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(foregroundOpacity))
                }

                HStack(spacing: 24) {
                    HStack(spacing: 6) {
                        Image(systemName: "tortoise.fill")
                            .foregroundStyle(
                                .primary.opacity(foregroundOpacity)
                            )
                            .font(.caption)
                        Slider(value: $speed, in: 1...10, step: 0.5)
                            .frame(width: 80)
                            .tint(.primary.opacity(0.7))
                            .onChange(of: speed) { _, _ in
                                if isPlaying { restartTimer() }
                            }
                        Image(systemName: "hare.fill")
                            .foregroundStyle(
                                .primary.opacity(foregroundOpacity)
                            )
                            .font(.caption)

                        Divider()
                            .frame(height: 16)
                            .opacity(0.0)

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                toggleShuffle()
                            }
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.caption)
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                        .padding(6)
                        .contentShape(Circle())
                        .background(
                            shuffle ? Color.accentColor
                                .opacity(0.3) : Color.clear,
                            in: Circle()
                        )
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .background(.thinMaterial, in: Capsule())
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 16) {
                        OverlayCircleButton(systemImage: "backward.fill", size: 36, font: .callout, shadow: false) {
                            navigatePrevious()
                        }

                        OverlayCircleButton(systemImage: isPlaying ? "pause.fill" : "play.fill", size: 48, font: .title3, shadow: false) {
                            togglePlayback()
                        }

                        OverlayCircleButton(systemImage: "forward.fill", size: 36, font: .callout, shadow: false) {
                            navigateNext()
                        }
                    }
                    .fixedSize()

                    HStack(spacing: 8) {
                        Text(currentPhoto.name)
                            .font(.caption)
                            .foregroundStyle(.primary.opacity(foregroundOpacity))
                            .lineLimit(1)
                            .frame(maxWidth: 120)

                        FavoriteButton(
                            photo: currentPhoto,
                            inactiveColor: .primary.opacity(foregroundOpacity)
                        )
                            .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .fixedSize()
                    .background(.thinMaterial, in: Capsule())
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .backgroundExtensionEffect()
        }
    }

    // MARK: - Info Panel

    private var infoPanel: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Image Info")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Divider()

                    InfoRow(label: "Name", value: currentPhoto.name)
                    InfoRow(label: "Format", value: currentPhoto.fileExtension)
                    InfoRow(label: "Size", value: currentPhoto.fileSizeFormatted)
                    InfoRow(label: "Modified", value: currentPhoto.dateModified.formatted(date: .abbreviated, time: .shortened))

                    if let image = currentImage {
                        let rep = image.representations.first
                        let w = rep?.pixelsWide ?? Int(image.size.width)
                        let h = rep?.pixelsHigh ?? Int(image.size.height)
                        InfoRow(label: "Dimensions", value: "\(w) \u{00D7} \(h) px")
                    }

                    InfoRow(label: "Path", value: currentPhoto.url.path, url: currentPhoto.url)
                }
                .padding(16)
                .glassEffect(.regular, in: .rect(cornerRadius: 12))
                .frame(width: 300)
                .padding(20)
            }
        }
    }

    // MARK: - Chrome Visibility

    private func resetChromeTimer() {
        chromeHideTask?.cancel()
        withAnimation(.easeOut(duration: 0.25)) {
            chromeVisible = true
        }
        chromeHideTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.5)) {
                chromeVisible = false
            }
        }
    }

    // MARK: - Navigation

    private func navigatePrevious() {
        guard !displayOrder.isEmpty else { return }
        if slideshowMode {
            let atStart = currentIndex == 0
            let previousIndex = atStart ? displayOrder.count - 1 : currentIndex - 1
            scrolledPhotoID = displayOrder[previousIndex].id
            if isPlaying { restartTimer() }
        } else {
            guard currentIndex > 0 else { return }
            scrolledPhotoID = displayOrder[currentIndex - 1].id
        }
    }

    private func navigateNext() {
        guard !displayOrder.isEmpty else { return }
        if slideshowMode {
            let atEnd = currentIndex >= displayOrder.count - 1
            if atEnd && shuffle {
                reshuffleFromCurrent()
            }
            let nextIndex: Int
            if atEnd {
                nextIndex = shuffle && displayOrder.count > 1 ? 1 : 0
            } else {
                nextIndex = currentIndex + 1
            }
            scrolledPhotoID = displayOrder[nextIndex].id
            if isPlaying { restartTimer() }
        } else {
            guard currentIndex < displayOrder.count - 1 else { return }
            scrolledPhotoID = displayOrder[currentIndex + 1].id
        }
    }

    // MARK: - Slideshow Control

    private func togglePlayback() {
        isPlaying.toggle()
        if isPlaying {
            restartTimer()
        } else {
            slideshowTask?.cancel()
        }
    }

    private func restartTimer() {
        slideshowTask?.cancel()
        slideshowTask = Task {
            while !Task.isCancelled && isPlaying {
                try? await Task.sleep(for: .seconds(interval))
                if !Task.isCancelled {
                    await MainActor.run {
                        navigateNext()
                    }
                }
            }
        }
    }

    private func toggleShuffle() {
        shuffle.toggle()
        if shuffle {
            reshuffleFromCurrent()
        } else {
            displayOrder = photos
        }
    }

    private func reshuffleFromCurrent() {
        let currentID = scrolledPhotoID
        guard let current = photos.first(where: { $0.id == currentID }) else {
            displayOrder = photos.shuffled()
            return
        }
        var remaining = photos.filter { $0.id != currentID }
        remaining.shuffle()
        displayOrder = [current] + remaining
    }

    private func dismiss() {
        slideshowTask?.cancel()
        chromeHideTask?.cancel()
        isPresented = false
    }

    // MARK: - Image Loading

    private func loadCurrentImage() {
        currentImage = nil
        let url = currentPhoto.url
        Task.detached {
            let image = NSImage(contentsOf: url)
            await MainActor.run {
                withAnimation(.easeIn(duration: 0.15)) {
                    currentImage = image
                }
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func diagonalScrollBehavior() -> some View {
        if #available(macOS 27.3, *) {
            scrollGestureAxisLock(.disabled)
        } else {
            self
        }
    }
}

// MARK: - Image Page

private struct PhotoPageView: View {
    let photo: PhotoItem
    @Binding var scale: CGFloat
    @Binding var offset: CGSize
    let minScale: CGFloat
    let maxScale: CGFloat
    @State private var image: NSImage?
    @State private var lastScaleValue: CGFloat = 1.0
    @State private var isMagnifying = false

    var body: some View {
        GeometryReader { geometry in
            let viewSize = geometry.size
            if let image {
                let imageSize = imagePixelSize(image)
                let fitScale = fitScaleFactor(imageSize: imageSize, viewSize: viewSize)
                let displayWidth = imageSize.width * fitScale * scale
                let displayHeight = imageSize.height * fitScale * scale

                ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: displayWidth, height: displayHeight)
                        .offset(offset)
                        .frame(minWidth: viewSize.width, minHeight: viewSize.height)
                        .gesture(magnificationGesture)
                        .gesture(dragGesture)
                        .onChange(of: scale) { _, newValue in
                            if !isMagnifying {
                                lastScaleValue = newValue
                            }
                        }
                }
                .scrollDisabled(scale <= 1.0)
                .diagonalScrollBehavior()
                .scrollIndicators(.hidden)
            } else {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .frame(width: viewSize.width, height: viewSize.height)
            }
        }
        .task(id: photo.id) {
            let url = photo.url
            let loaded = await Task.detached {
                NSImage(contentsOf: url)
            }.value
            image = loaded
        }
    }

    private func imagePixelSize(_ image: NSImage) -> CGSize {
        if let rep = image.representations.first {
            return CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        return image.size
    }

    private func fitScaleFactor(imageSize: CGSize, viewSize: CGSize) -> CGFloat {
        guard imageSize.width > 0, imageSize.height > 0 else { return 1.0 }
        let scaleX = viewSize.width / imageSize.width
        let scaleY = viewSize.height / imageSize.height
        return min(scaleX, scaleY)
    }

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                isMagnifying = true
                let newScale = lastScaleValue * value
                scale = max(minScale, min(maxScale, newScale))
            }
            .onEnded { value in
                let newScale = lastScaleValue * value
                scale = max(minScale, min(maxScale, newScale))
                lastScaleValue = scale
                isMagnifying = false
            }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                offset = value.translation
            }
            .onEnded { _ in
                // Keep the offset where the user left it
            }
    }
}

// MARK: - Info Row

struct InfoRow: View {
    let label: String
    let value: String
    var url: URL? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                Text(value)
                    .font(.callout)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .truncationMode(.middle)
                if let url {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Image(systemName: "arrow.forward.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Reveal in Finder")
                }
            }
        }
    }
}

// MARK: - OverlayCircleButton

struct OverlayCircleButton: View {
    let systemImage: String
    var size: CGFloat = 44
    var font: Font = .title
    var shadow: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(font)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .background(.thinMaterial, in: Circle())
    }
}

// MARK: - Previews

#Preview("Image Detail") {
    let photos = [
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Dome Light.heic")),
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Dome Dark.heic")),
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Tree Dark.heic")),
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Big Sur Coastline.heic")),
    ]
    PhotoDetailView(
        photos: photos,
        isPresented: .constant(true),
        showInfo: .constant(false),
        scrolledPhotoID: .constant(photos[0].id),
        chromeVisible: .constant(true)
    )
    .environmentObject(FavoritesManager())
    .frame(width: 900, height: 600)
}

#Preview("Slideshow") {
    let photos = [
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Dome Light.heic")),
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Dome Dark.heic")),
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Tree Dark.heic")),
        PhotoItem(url: URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/Big Sur Coastline.heic")),
    ]
    PhotoDetailView(
        photos: photos,
        isPresented: .constant(true),
        showInfo: .constant(false),
        scrolledPhotoID: .constant(photos[0].id),
        chromeVisible: .constant(true),
        slideshowMode: true
    )
    .environmentObject(FavoritesManager())
    .frame(width: 900, height: 600)
}

#Preview("Info Row") {
    VStack(alignment: .leading, spacing: 12) {
        InfoRow(label: "Name", value: "sunset_beach.jpg")
        InfoRow(label: "Size", value: "3.2 MB")
        InfoRow(label: "Dimensions", value: "4032 \u{00D7} 3024 px")
    }
    .padding()
    .frame(width: 280)
}
