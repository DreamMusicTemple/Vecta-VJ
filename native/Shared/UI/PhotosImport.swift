import SwiftUI
import PhotosUI
import CoreTransferable
import ImageIO
import UniformTypeIdentifiers

/// Import from Photos through Apple's photo picker: no permission prompt, and Vektur VJ only receives the item chosen.
/// Videos (Photos keeps them as .mov, usually HEVC) arrive in their original form, so even long clips import without
/// re-encoding; HEIC photos are converted to JPEG. The item loads into the selected slot.
struct PhotosImport: ViewModifier {
    @ObservedObject var store: VJStore
    @State private var item: PhotosPickerItem?
    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $store.pickPhotos, selection: $item, matching: .any(of: [.videos, .images]),
                          preferredItemEncoding: .current)
            .onChange(of: item) { _, picked in
                guard let picked else { return }
                item = nil
                let isVideo = picked.supportedContentTypes.contains { $0.conforms(to: .movie) }
                store.flash(isVideo ? "Importing the video from Photos…" : "Importing the photo from Photos…")
                Task {
                    let media = try? await picked.loadTransferable(type: PickedMedia.self)
                    await MainActor.run {
                        guard let media else { store.flash("Couldn't import that item from Photos"); return }
                        store.importMedia(media.url, name: media.isVideo ? "Photos video" : "Photos image")
                        try? FileManager.default.removeItem(at: media.url)
                    }
                }
            }
    }
}

/// A photo or video from the picker, copied to a temporary file the app owns.
struct PickedMedia: Transferable {
    let url: URL
    let isVideo: Bool
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { PickedMedia(url: try copy($0.file, fallback: "mov"), isVideo: true) }
        FileRepresentation(importedContentType: .image) { PickedMedia(url: try image($0.file), isVideo: false) }
    }
    private static func copy(_ src: URL, fallback: String) throws -> URL {
        let ext = src.pathExtension.isEmpty ? fallback : src.pathExtension.lowercased()
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent("Photos-\(UUID().uuidString.prefix(8)).\(ext)")
        try FileManager.default.copyItem(at: src, to: dst)
        return dst
    }
    /// JPEG and PNG are kept as they are; anything else (HEIC, HEIF, DNG…) becomes a JPEG.
    private static func image(_ src: URL) throws -> URL {
        let ext = src.pathExtension.lowercased()
        if ["jpg", "jpeg", "png", "gif"].contains(ext) { return try copy(src, fallback: "jpg") }
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent("Photos-\(UUID().uuidString.prefix(8)).jpg")
        guard let s = CGImageSourceCreateWithURL(src as CFURL, nil),
              let d = CGImageDestinationCreateWithURL(dst as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw CocoaError(.fileReadCorruptFile) }
        let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92]
        CGImageDestinationAddImageFromSource(d, s, 0, opts as CFDictionary)
        guard CGImageDestinationFinalize(d) else { throw CocoaError(.fileWriteUnknown) }
        return dst
    }
}
