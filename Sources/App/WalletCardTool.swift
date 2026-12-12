// SPDX-License-Identifier: GPL-3.0-only
//
//  WalletCardTool.swift
//  Wallet pass artwork replacement, card detail page, and interactive crop.
//

import SwiftUI
import PhotosUI
import UIKit

struct WalletCardTool: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            if let error = model.errorText {
                Section {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                    Button(L("Retry")) { Task { await model.rescan() } }
                } header: {
                    Label(L("Not connected"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }

            if !model.cards.isEmpty {
                Section {
                    ForEach(model.cards) { card in
                        NavigationLink {
                            CardDetailView(cardID: card.id)
                        } label: {
                            CardRowContent(card: card)
                        }
                    }
                } header: {
                    Text(L("Cards"))
                }
            } else if model.errorText == nil {
                Section {
                    HStack { Spacer(); ProgressView(); Spacer() }
                }
            }
        }
        .navigationTitle(L("Wallet Card Face"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await model.rescan() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(model.busy)
            }
        }
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .alert(Brand.name, isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button(L("OK")) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}

// MARK: - Card detail (second-level page)

struct CardDetailView: View {
    let cardID: String

    @EnvironmentObject private var model: AppModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPicker = false
    @State private var pickedImage: IdentifiableImage?
    @State private var pendingRestore: BackupEntry?

    struct IdentifiableImage: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    private var card: WalletCard? {
        model.cards.first { $0.id == cardID }
    }

    private var cardBackups: [BackupEntry] {
        model.backups.filter { $0.cardID == cardID }
    }

    /// Earliest backup for this card (its original artwork before the first edit).
    private var originalBackup: BackupEntry? {
        cardBackups.last
    }

    var body: some View {
        List {
            if let card {
                Section {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemFill))
                        if let data = card.thumbnailPNG, let image = UIImage(data: data) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(systemName: "creditcard")
                                .font(.system(size: 40, weight: .light))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .aspectRatio(1536.0 / 969.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section {
                    Button {
                        showPicker = true
                    } label: {
                        Label(L("Change Card Face"), systemImage: "photo.on.rectangle")
                    }
                    .disabled(model.busy)

                    if let original = originalBackup {
                        Button(role: .destructive) {
                            pendingRestore = original
                        } label: {
                            Label(L("Restore Original Card Face"), systemImage: "arrow.uturn.backward")
                        }
                        .disabled(model.busy)
                    }
                }

                Section(L("Card Info")) {
                    LabeledContent(L("Name"), value: card.displayName)
                    if !card.subtitle.isEmpty {
                        LabeledContent(L("Subtitle"), value: card.subtitle)
                    }
                    if !card.passType.isEmpty {
                        LabeledContent(L("Type"), value: card.passType)
                    }
                    LabeledContent(L("Backups"), value: "\(cardBackups.count)")
                }

                if cardBackups.count > 1 {
                    Section(L("Backup History")) {
                        ForEach(cardBackups) { entry in
                            Button {
                                pendingRestore = entry
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.createdAt, style: .date)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                        Text(entry.createdAt, style: .time)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(L("Restore"))
                                        .font(.subheadline)
                                        .foregroundStyle(.blue)
                                }
                            }
                            .disabled(model.busy)
                        }
                    }
                }

                if card.organization.contains("Apple") {
                    Section {
                        Label(L("Apple Card and Apple Cash render in real time with Metal and have no static artwork, so a replacement will not show."), systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(card?.displayName ?? L("Card"))
        .navigationBarTitleDisplayMode(.inline)
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    pickedImage = IdentifiableImage(image: image)
                }
                pickerItem = nil
            }
        }
        .sheet(item: $pickedImage) { payload in
            if let card {
                SkinPreviewSheet(card: card, image: payload.image) { png in
                    Task { await model.apply(pngData: png, to: card) }
                }
            }
        }
        .alert(L("Restore this backup?"), isPresented: Binding(
            get: { pendingRestore != nil },
            set: { if !$0 { pendingRestore = nil } }
        )) {
            Button(L("Restore"), role: .destructive) {
                if let entry = pendingRestore {
                    pendingRestore = nil
                    Task { await model.restore(entry) }
                }
            }
            Button(L("Cancel"), role: .cancel) { pendingRestore = nil }
        } message: {
            if let entry = pendingRestore {
                Text(entry.cardName)
            }
        }
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .background(
            Color.clear.alert(Brand.name, isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { if !$0 { model.alertMessage = nil } }
            )) {
                Button(L("OK")) { model.alertMessage = nil }
            } message: {
                Text(model.alertMessage ?? "")
            }
        )
    }
}

struct CardRowContent: View {
    let card: WalletCard

    var body: some View {
        HStack(spacing: 14) {
            CardThumbnail(data: card.thumbnailPNG)
            VStack(alignment: .leading, spacing: 3) {
                Text(card.displayName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                let sub = card.subtitle.isEmpty ? card.passType : card.subtitle
                if !sub.isEmpty {
                    Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
        }
        .padding(.vertical, 6)
    }
}

struct CardThumbnail: View {
    let data: Data?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(uiColor: .secondarySystemFill))
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "creditcard")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 100, height: 63)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Interactive crop & write

struct SkinPreviewSheet: View {
    let card: WalletCard
    let image: UIImage
    let onApply: (Data) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var normalized: UIImage?
    @State private var zoom: CGFloat = 1.0
    @State private var lastZoom: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var viewportSize: CGSize = .zero
    @State private var isInteracting = false
    @State private var rendering = false

    private let minZoom: CGFloat = 1.0
    private let maxZoom: CGFloat = 5.0
    private let cardAspect: CGFloat = 1536.0 / 969.0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    GeometryReader { geo in
                        let vp = geo.size
                        ZStack {
                            Color(uiColor: .secondarySystemBackground)
                            if let img = normalized {
                                let base = max(vp.width / img.size.width, vp.height / img.size.height)
                                let w = img.size.width * base * zoom
                                let h = img.size.height * base * zoom
                                Image(uiImage: img)
                                    .resizable()
                                    .frame(width: w, height: h)
                                    .offset(offset)
                            } else {
                                ProgressView()
                            }

                            if isInteracting {
                                CropGridOverlay()
                            }
                        }
                        .frame(width: vp.width, height: vp.height)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.primary.opacity(isInteracting ? 0.35 : 0.12), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    isInteracting = true
                                    let candidate = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                    offset = clampedOffset(candidate, zoom: zoom, viewport: vp)
                                }
                                .onEnded { _ in
                                    lastOffset = offset
                                    isInteracting = false
                                }
                        )
                        .simultaneousGesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    isInteracting = true
                                    let nextZoom = min(maxZoom, max(minZoom, lastZoom * value))
                                    zoom = nextZoom
                                    offset = clampedOffset(offset, zoom: nextZoom, viewport: vp)
                                }
                                .onEnded { _ in
                                    lastZoom = zoom
                                    lastOffset = offset
                                    isInteracting = false
                                }
                        )
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { resizeViewport(to: $0) }
                    }
                    .aspectRatio(cardAspect, contentMode: .fit)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text(L("Drag to reposition and pinch to zoom."))
                }

                Section {
                    HStack {
                        Text(L("Zoom"))
                        Slider(value: Binding(
                            get: { zoom },
                            set: { next in
                                zoom = next
                                lastZoom = next
                                offset = clampedOffset(offset, zoom: next, viewport: viewportSize)
                                lastOffset = offset
                            }
                        ), in: minZoom...maxZoom)
                        Text(String(format: "%.1f×", zoom))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }

                    if zoom > 1.001 || offset != .zero {
                        Button(L("Reset Crop")) {
                            withAnimation(.easeOut(duration: 0.2)) {
                                zoom = 1.0
                                lastZoom = 1.0
                                offset = .zero
                                lastOffset = .zero
                            }
                        }
                    }

                    LabeledContent(L("Card"), value: card.displayName)
                    LabeledContent(L("Output"), value: "1536×969 · PNG / PDF")
                }

                if card.organization.contains("Apple") {
                    Section {
                        Label(L("Apple Card and Apple Cash render in real time with Metal and have no static artwork, so a replacement will not show."), systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(L("Crop & Preview"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("Write")) {
                        guard let img = normalized, !rendering else { return }
                        rendering = true
                        let z = zoom, off = offset, vp = viewportSize
                        Task {
                            let png = await Task.detached(priority: .userInitiated) {
                                Skins.cropAndRender(img, zoom: z, offset: off, viewportSize: vp, outputSize: Skins.cardSize)
                            }.value
                            rendering = false
                            if let png {
                                onApply(png)
                                dismiss()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(normalized == nil || rendering)
                }
            }
        }
        .task {
            let prep = await Task.detached(priority: .userInitiated) {
                Skins.normalize(image)
            }.value
            normalized = prep
        }
    }

    private func resizeViewport(to size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let previous = viewportSize
        viewportSize = size
        guard previous.width > 0, previous.height > 0 else { return }
        // Preserve the crop center when the fixed-aspect preview changes size.
        let scaled = CGSize(width: offset.width * size.width / previous.width,
                            height: offset.height * size.height / previous.height)
        offset = clampedOffset(scaled, zoom: zoom, viewport: size)
        lastOffset = offset
    }

    private func clampedOffset(_ proposed: CGSize, zoom: CGFloat, viewport: CGSize) -> CGSize {
        guard let img = normalized,
              img.size.width > 0, img.size.height > 0,
              viewport.width > 0, viewport.height > 0 else { return .zero }
        let base = max(viewport.width / img.size.width, viewport.height / img.size.height)
        let displayedW = img.size.width * base * zoom
        let displayedH = img.size.height * base * zoom
        let maxX = max(0, (displayedW - viewport.width) / 2)
        let maxY = max(0, (displayedH - viewport.height) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, proposed.width)),
            height: min(maxY, max(-maxY, proposed.height))
        )
    }
}

private struct CropGridOverlay: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                for i in 1...2 {
                    let x = w * CGFloat(i) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: h))
                    let y = h * CGFloat(i) / 3
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Color.white.opacity(0.45), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Busy overlay

struct BusyOverlay: View {
    let title: String
    let log: [String]

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(title).font(.subheadline.weight(.medium))
                }
                if !log.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(log.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.caption2.monospaced()).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 150)
                }
            }
            .padding(18)
            .frame(maxWidth: 300, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
        }
    }
}
