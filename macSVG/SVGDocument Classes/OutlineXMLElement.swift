import Foundation

/// An element that is equal only to itself.
///
/// NSOutlineView looks up its rows by hash and equality. A plain XMLElement has the same hash as all others with
/// its name and compares contents, so the time to show the outline grew with the square of the number of elements:
/// 17 seconds for 6,000 of them.
@objc(MacSVGOutlineXMLElement)
final class OutlineXMLElement: XMLElement {
    override var hash: Int { ObjectIdentifier(self).hashValue }

    override func isEqual(_ object: Any?) -> Bool { object as AnyObject? === self }
}

/// Reads XML into elements that the outline can show quickly. Copies of the elements and of the document keep the class.
@objc(MacSVGOutlineXMLDocument)
final class OutlineXMLDocument: XMLDocument {
    override class func replacementClass(for cls: AnyClass) -> AnyClass {
        cls == XMLElement.self ? OutlineXMLElement.self : super.replacementClass(for: cls)
    }
}
