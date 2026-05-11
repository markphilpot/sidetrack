import XCTest
@testable import Sidetrack

final class URLRouterTests: XCTestCase {

    func test_extensionDetection_jpg() {
        XCTAssertTrue(URLRouter.hasFileExtension(URL(string: "https://example.com/photo.jpg")!))
    }

    func test_extensionDetection_pdf() {
        XCTAssertTrue(URLRouter.hasFileExtension(URL(string: "https://example.com/doc.pdf")!))
    }

    func test_extensionDetection_zip() {
        XCTAssertTrue(URLRouter.hasFileExtension(URL(string: "https://example.com/archive.zip")!))
    }

    func test_extensionDetection_noExtension() {
        XCTAssertFalse(URLRouter.hasFileExtension(URL(string: "https://example.com/page")!))
    }

    func test_extensionDetection_trailingSlash() {
        XCTAssertFalse(URLRouter.hasFileExtension(URL(string: "https://example.com/")!))
    }

    func test_extensionDetection_noPath() {
        XCTAssertFalse(URLRouter.hasFileExtension(URL(string: "https://example.com")!))
    }

    func test_filename_fromSimplePath() {
        XCTAssertEqual(URLRouter.filename(for: URL(string: "https://example.com/photo.jpg")!), "photo.jpg")
    }

    func test_filename_fromNestedPath() {
        XCTAssertEqual(URLRouter.filename(for: URL(string: "https://example.com/gallery/summer/sunset.png")!), "sunset.png")
    }

    func test_isFileLikeContentType_image() {
        XCTAssertTrue(URLRouter.isFileLikeContentType("image/jpeg"))
        XCTAssertTrue(URLRouter.isFileLikeContentType("image/png"))
    }

    func test_isFileLikeContentType_pdf() {
        XCTAssertTrue(URLRouter.isFileLikeContentType("application/pdf"))
    }

    func test_isFileLikeContentType_html() {
        XCTAssertFalse(URLRouter.isFileLikeContentType("text/html"))
        XCTAssertFalse(URLRouter.isFileLikeContentType("text/html; charset=utf-8"))
    }

    func test_isFileLikeContentType_plainText() {
        XCTAssertFalse(URLRouter.isFileLikeContentType("text/plain"))
    }

    func test_contentDisposition_quotedFilename() {
        XCTAssertEqual(URLRouter.filename(fromContentDisposition: #"attachment; filename="Some.Show.torrent""#), "Some.Show.torrent")
    }

    func test_contentDisposition_unquotedFilename() {
        XCTAssertEqual(URLRouter.filename(fromContentDisposition: "attachment; filename=simple.torrent"), "simple.torrent")
    }

    func test_contentDisposition_rfc5987() {
        XCTAssertEqual(URLRouter.filename(fromContentDisposition: "attachment; filename*=UTF-8''Some%20Show.torrent"), "Some Show.torrent")
    }

    func test_contentDisposition_rfc5987_preferredOverPlain() {
        XCTAssertEqual(URLRouter.filename(fromContentDisposition: #"attachment; filename="fallback.torrent"; filename*=UTF-8''Better%20Name.torrent"#), "Better Name.torrent")
    }

    func test_contentDisposition_missingFilename() {
        XCTAssertNil(URLRouter.filename(fromContentDisposition: "attachment"))
    }
}
