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

struct PhotoCollection: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var path: String
    var bookmarkData: Data?
    var dateAdded: Date
    var photoCount: Int
    var recurseSubdirectories: Bool
    var isPasswordProtected: Bool
    var coverImageID: String?
    var usesAutomaticCoverImage: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case path
        case bookmarkData
        case dateAdded
        case photoCount
        case recurseSubdirectories
        case isPasswordProtected
        case coverImageID
        case usesAutomaticCoverImage
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        path = try values.decode(String.self, forKey: .path)
        bookmarkData = try values.decodeIfPresent(Data.self, forKey: .bookmarkData)
        dateAdded = try values.decode(Date.self, forKey: .dateAdded)
        photoCount = try values.decode(Int.self, forKey: .photoCount)
        recurseSubdirectories = try values.decode(Bool.self, forKey: .recurseSubdirectories)
        isPasswordProtected = try values.decode(Bool.self, forKey: .isPasswordProtected)
        coverImageID = try values.decodeIfPresent(String.self, forKey: .coverImageID)
        usesAutomaticCoverImage = try values.decodeIfPresent(Bool.self, forKey: .usesAutomaticCoverImage) ?? true
    }

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        bookmarkData: Data? = nil,
        photoCount: Int = 0,
        recurseSubdirectories: Bool = false,
        isPasswordProtected: Bool = false,
        coverImageID: String? = nil,
        usesAutomaticCoverImage: Bool = true
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.bookmarkData = bookmarkData
        self.dateAdded = Date()
        self.photoCount = photoCount
        self.recurseSubdirectories = recurseSubdirectories
        self.isPasswordProtected = isPasswordProtected
        self.coverImageID = coverImageID
        self.usesAutomaticCoverImage = usesAutomaticCoverImage
    }
}
