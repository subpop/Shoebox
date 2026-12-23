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

struct SettingsView: View {
    var body: some View {
        Form {
            AppearanceSettingsSection()
            PrivacySettingsSection()
            AdvancedSettingsSection()
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 520)
    }
}

// MARK: - Appearance

private struct AppearanceSettingsSection: View {
    @AppStorage("collageGridSize") private var collageGridSize = 2

    var body: some View {
        Section {
            HStack(spacing: 12) {
                CollageOptionTile(gridSize: 1, selection: $collageGridSize)
                CollageOptionTile(gridSize: 2, selection: $collageGridSize)
                CollageOptionTile(gridSize: 3, selection: $collageGridSize)
            }
            .padding(.vertical, 4)
        } header: {
            Text("Appearance")
        } footer: {
            Text("Choose how many images appear in each collection collage.")
        }
    }
}

private struct CollageOptionTile: View {
    let gridSize: Int
    @Binding var selection: Int

    private var isSelected: Bool {
        selection == gridSize
    }

    private var optionTitle: Text {
        Text("^[\(gridSize * gridSize) Image](inflect: true)")
    }

    var body: some View {
        Button {
            selection = gridSize
        } label: {
            VStack(spacing: 8) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: gridSize),
                    spacing: 4
                ) {
                    ForEach(0..<(gridSize * gridSize), id: \.self) { index in
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.accentColor.opacity(index.isMultiple(of: 2) ? 0.3 : 0.18))
                            .overlay {
                                Image(systemName: "photo")
                                    .font(.system(size: gridSize == 1 ? 28 : gridSize == 2 ? 20 : 13))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
                .frame(width: 116, height: 116)

                optionTitle
                    .font(.callout)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(optionTitle)
        .accessibilityHint("Use a \(gridSize) by \(gridSize) image collage")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Privacy

private struct PrivacySettingsSection: View {
    @EnvironmentObject private var collectionManager: CollectionManager
    @State private var showSetPasswordSheet = false

    private var lockMethodBinding: Binding<LockMethod> {
        Binding(
            get: { collectionManager.lockMethod },
            set: { collectionManager.setLockMethod($0) }
        )
    }

    var body: some View {
        Section {
            Picker("Lock collections with", selection: lockMethodBinding) {
                Text("Login Password").tag(LockMethod.loginPassword)
                Text("Custom Password").tag(LockMethod.customPassword)
            }
            .pickerStyle(.radioGroup)

            if collectionManager.lockMethod == .customPassword {
                Button(collectionManager.hasCustomPassword ? "Change Password…" : "Set Password…") {
                    showSetPasswordSheet = true
                }
                .padding(.leading, 20)
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text("Choose how password-protected collections are unlocked.")
        }
        .sheet(isPresented: $showSetPasswordSheet) {
            SetPasswordSheet { password in
                collectionManager.setCustomPassword(password)
            }
        }
    }
}

// MARK: - Advanced

private struct AdvancedSettingsSection: View {
    @State private var showClearCacheConfirmation = false

    var body: some View {
        Section {
            Button("Clear Cache…") {
                showClearCacheConfirmation = true
            }
            .confirmationDialog(
                "Clear all cached thumbnails and image index data?",
                isPresented: $showClearCacheConfirmation,
                titleVisibility: .visible
            ) {
                Button("Clear Cache", role: .destructive) {
                    clearAllCaches()
                }
            } message: {
                Text("Thumbnails and search index data will be regenerated as needed. This cannot be undone.")
            }
        } header: {
            Text("Advanced")
        }
    }

    private func clearAllCaches() {
        Task {
            await ThumbnailCache.shared.clearCache()
            await ImageIndexer.shared.clearCache()
            await MainActor.run {
                CollectionThumbnailProvider.shared.invalidateAll()
                NotificationCenter.default.post(name: .cachesCleared, object: nil)
            }
        }
    }
}

#Preview("Settings") {
    SettingsView()
        .environmentObject(CollectionManager())
}
