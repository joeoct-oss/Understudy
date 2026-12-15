//
//  TemporaryFileRecord.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    @_spi(Reflection) import Swift
    import FoundationNetworking

    /// Records `file` as the finished download's file of `loading`, where Linux's Foundation looks
    /// for it, and gives whether it did.
    ///
    /// When a download ends, Foundation reads its file from
    /// `loading.properties[.temporaryFileURL]`, which only its own loader fills in: the property
    /// and its key are internal, so a `URLProtocol` subclass can't set them. Foundation reads them
    /// from whichever instance the stub finishes with, so the stub writes its own inherited copy
    /// of the property, by its place in the instance, which the runtime's own description of
    /// `URLProtocol` gives. The key is made from the key type itself, an enum whose raw value is
    /// `"temporaryFileURL"`. The entry is added through a pointer of the property's own type, so
    /// the old value is released and the new one kept, as an assignment does.
    ///
    /// Any mismatch, a Foundation that renames the property, changes its type or its key, gives
    /// `false` and writes nothing, never a guess; the download then fails cleanly. The Linux tests
    /// fail by name if that happens, so a new Foundation can't make it quietly.
    func recordTemporaryFile(_ file: URL, on loading: URLProtocol) -> Bool {
        let instance = Unmanaged.passUnretained(loading).toOpaque()
        return propertiesField().map { field in field.type.addTemporaryFile(file, at: instance + field.offset) }
            ?? false
    }

    /// Where `URLProtocol`'s `properties` sits in an instance, and its type, or `nil` when this
    /// Foundation has no such property of a type the stub can write the entry into, from the
    /// runtime's description of the class. Looked up for each download, which reads a handful of
    /// fields, so no lookup is shared between threads.
    private func propertiesField() -> PropertiesField? {
        // `var` because the loop over the class's fields sets it once it finds the property.
        var found: PropertiesField?
        // The standard library's `_EachFieldOptions.classType`, which Swift 6 can't read from
        // concurrent code since the library declares it as a `static var`.
        let classType = _EachFieldOptions(rawValue: 1 << 0)
        _ = _forEachField(of: URLProtocol.self, options: classType) { name, offset, fieldType, _ in
            let fileRecordType = String(cString: name) == "properties" ? fieldType as? any FileRecord.Type : nil
            found = fileRecordType.map { recordType in PropertiesField(offset: offset, type: recordType) }
            return found == nil
        }
        return found
    }

    /// Where `URLProtocol`'s `properties` sits in an instance, and its type.
    private struct PropertiesField {
        /// The bytes from the start of the instance to the property.
        let offset: Int

        /// The property's type.
        let type: any FileRecord.Type
    }

    /// A record a download's file can be added to: a dictionary whose keys are an enum with a
    /// `"temporaryFileURL"` case and whose values can hold a `URL`.
    private protocol FileRecord {
        /// Adds `file` under the `"temporaryFileURL"` key to the record at `pointer`, and gives
        /// whether it could.
        static func addTemporaryFile(_ file: URL, at pointer: UnsafeMutableRawPointer) -> Bool
    }

    extension Dictionary: FileRecord {
        fileprivate static func addTemporaryFile(_ file: URL, at pointer: UnsafeMutableRawPointer) -> Bool {
            let rawKeyType = Key.self as? any RawRepresentable.Type
            let key = rawKeyType.flatMap { keyType in temporaryFileKey(of: keyType) } as? Key
            let entry = key.flatMap { recordKey in (file as? Value).map { fileValue in (recordKey, fileValue) } }
            _ = entry.map { recordKey, fileValue in
                pointer.assumingMemoryBound(to: Self.self).pointee[recordKey] = fileValue
            }
            return entry != nil
        }
    }

    /// The key whose raw value is `"temporaryFileURL"`, or `nil` when `keyType` has none.
    private func temporaryFileKey<KeyType: RawRepresentable>(of keyType: KeyType.Type) -> KeyType? {
        ("temporaryFileURL" as? KeyType.RawValue).flatMap { rawValue in KeyType(rawValue: rawValue) }
    }
#else
    /// Apple's loading system writes a download's file itself, so the stub never records one.
    func recordTemporaryFile(_: URL, on _: URLProtocol) -> Bool {
        false
    }
#endif
