import Foundation
import IslaCore
import Testing

@Suite struct FileConversionTests {
    @Test func offersOtherFormats() {
        #expect(FileConversion.targets(for: "PNG") == ["jpg", "heic", "pdf"])
        #expect(FileConversion.targets(for: "jpeg") == ["png", "heic", "pdf"])
        #expect(FileConversion.targets(for: "mov") == ["mp4", "m4a"])
        #expect(FileConversion.targets(for: "m4a").isEmpty)
        #expect(FileConversion.targets(for: "wav") == ["m4a"])
        #expect(FileConversion.targets(for: "zip").isEmpty)
    }

    @Test func neverOverwrites() {
        let file = URL(fileURLWithPath: "/tmp/a/photo.png")
        let taken: Set<String> = ["/tmp/a/photo.jpg", "/tmp/a/photo 2.jpg"]
        let out = FileConversion.output(for: file, as: "jpg") { taken.contains($0.path) }
        #expect(out.path == "/tmp/a/photo 3.jpg")
    }

    @Test func batchOffersEachKindsFormats() {
        let options = FileConversion.batchOptions(for: ["png", "JPG", "mov", "txt"])
        #expect(options.map(\.kind) == [.images, .videos])
        #expect(options[0].targets == ["jpg", "png", "heic", "pdf"]) // png can go to jpg, jpg to png
        #expect(options[1].targets == ["mp4", "m4a"])
        #expect(FileConversion.batchOptions(for: ["m4a", "txt"]).isEmpty) // nothing to convert
        #expect(FileConversion.kind(of: "MP3") == .audio)
    }
}
