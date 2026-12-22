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

import Foundation

enum ShoeboxKit {
    /// Resolved from Info.plist; derived from the DEVELOPMENT_TEAM build setting.
    static let appGroupIdentifier = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as! String
    static func storageKey(_ key: String) -> String {
        #if DEBUG
        return "development.\(key)"
        #else
        return key
        #endif
    }

    static let collectionsKey = storageKey("savedCollections")
    static let selectedCollectionIDKey = storageKey("selectedCollectionID")
    static let selectedCollectionKey = storageKey("selectedWidgetCollection")
    static let thumbnailsDirectoryName: String = {
        #if DEBUG
        return "WidgetThumbnails-Development"
        #else
        return "WidgetThumbnails"
        #endif
    }()
    static let focusPointsManifestName = "focus_points.json"
    static let favoritesKey = storageKey("favoritePhotos")
    static let lockPasswordHashKey = storageKey("lockPasswordHash")
    static let lockMethodKey = storageKey("lockMethod")
    static let favoritesCollectionID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    /// Max pixel dimension for thumbnails used in widget export and image analysis.
    static let processingThumbnailSize: CGFloat = 800

    /// Size used for grid thumbnail caching.
    static let gridThumbnailSize = CGSize(width: 300, height: 300)

    static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "heic", "heif",
        "tiff", "tif", "bmp", "webp"
    ]

    static var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    /// Base directory for all widget thumbnails.
    /// Falls back to Application Support if the App Group container is unavailable.
    static var widgetThumbnailsURL: URL? {
        if let containerURL = sharedContainerURL {
            return containerURL.appendingPathComponent(thumbnailsDirectoryName)
        }
        // Fallback for development without a provisioned App Group
        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let fallback = appSupport.appendingPathComponent("Shoebox").appendingPathComponent(thumbnailsDirectoryName)
            return fallback
        }
        return nil
    }

    /// Per-collection thumbnail subdirectory: `WidgetThumbnails/{collectionID}/`
    static func widgetThumbnailsURL(forCollectionID id: UUID) -> URL? {
        widgetThumbnailsURL?.appendingPathComponent(id.uuidString)
    }

    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    /// Load saved collections from shared UserDefaults.
    static func loadCollections(from defaults: UserDefaults = sharedDefaults) -> [PhotoCollection] {
        guard let data = defaults.data(forKey: collectionsKey),
              let decoded = try? JSONDecoder().decode([PhotoCollection].self, from: data)
        else { return [] }
        return decoded
    }

    /// Enumerates image file URLs in a directory, optionally recursing into subdirectories.
    static func imageURLs(
        in directory: URL,
        recursive: Bool = true,
        resourceKeys: [URLResourceKey]? = nil
    ) -> [URL] {
        var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]
        if !recursive {
            options.insert(.skipsSubdirectoryDescendants)
        }
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: resourceKeys,
            options: options
        ) else { return [] }

        var urls: [URL] = []
        while let fileURL = enumerator.nextObject() as? URL {
            if imageExtensions.contains(fileURL.pathExtension.lowercased()) {
                urls.append(fileURL)
            }
        }
        return urls
    }
}
