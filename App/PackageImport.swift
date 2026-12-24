import Foundation
import SwiftUI
import UniformTypeIdentifiers
import ImageIO

extension UTType {
    static let widgetPackage = UTType(exportedAs: ProcessIdentity.packageUTI, conformingTo: .json)
}

enum PackageImportError: LocalizedError {
    case unsupported, tooLarge, notFile, badJSON, unknownField(String), duplicateKey(String), excessiveStructure, badPoster, invalidPackage
    var errorDescription: String? {
        switch self {
        case .unsupported: return "仅支持 .wpack 或 .json 声明式组件包。SWT、ZIP、JS、JSX 不会被执行或导入。"
        case .tooLarge: return "组件包超过 1 MiB 本地导入预算。"
        case .notFile: return "请选一个普通的本地文件，不支持目录或符号链接。"
        case .badJSON: return "JSON 无法解析，请检查格式。"
        case .unknownField(let key): return "不支持的字段：\(key)。请移除后重新导入。"
        case .duplicateKey(let key): return "JSON 有重复字段：\(key)，已拒绝导入。"
        case .excessiveStructure: return "JSON 层级或节点数超过限制。"
        case .badPoster: return "图片必须是单帧 JPEG/PNG，≤256 KiB，宽高≤768，总像素≤400,000。"
        case .invalidPackage: return "版本、名称或字段数量不符合组件包规则。"
        }
    }
}

/// Conservative, bounded JSON lexical pass. Foundation still validates syntax and Swift types.
/// Reject duplicate object keys (including escape-equivalent keys), huge nesting, and trailing tokens.
private struct JSONGate {
    let bytes: [UInt8]
    var i = 0
    var nodes = 0
    init(_ data: Data) { bytes = Array(data) }
    mutating func inspect() throws {
        try value(0)
        whitespace()
        guard i == bytes.count else { throw PackageImportError.badJSON }
    }
    mutating func whitespace() {
        while i < bytes.count && [UInt8(9),10,13,32].contains(bytes[i]) { i += 1 }
    }
    mutating func consume(_ c: UInt8) -> Bool {
        whitespace()
        if i < bytes.count, bytes[i] == c { i += 1; return true }
        return false
    }
    mutating func stringToken() throws -> Range<Int> {
        whitespace()
        guard i < bytes.count, bytes[i] == 34 else { throw PackageImportError.badJSON }
        let start = i
        i += 1
        while i < bytes.count {
            let c = bytes[i]
            i += 1
            if c == 34 { return start..<i }
            if c == 92 {
                guard i < bytes.count else { throw PackageImportError.badJSON }
                i += 1
            } else if c < 32 {
                throw PackageImportError.badJSON
            }
        }
        throw PackageImportError.badJSON
    }
    mutating func value(_ depth: Int) throws {
        guard depth <= 16, nodes < 8192 else { throw PackageImportError.excessiveStructure }
        nodes += 1
        whitespace()
        guard i < bytes.count else { throw PackageImportError.badJSON }
        switch bytes[i] {
        case 123: // object
            i += 1
            if consume(125) { return }
            var keys = Set<String>()
            while true {
                let range = try stringToken()
                guard range.count <= 512,
                      let key = try? JSONDecoder().decode(String.self, from: Data(bytes[range])) else {
                    throw PackageImportError.badJSON
                }
                guard keys.insert(key).inserted else { throw PackageImportError.duplicateKey(key) }
                guard consume(58) else { throw PackageImportError.badJSON }
                try value(depth + 1)
                if consume(125) { return }
                guard consume(44) else { throw PackageImportError.badJSON }
            }
        case 91: // array
            i += 1
            if consume(93) { return }
            while true {
                try value(depth + 1)
                if consume(93) { return }
                guard consume(44) else { throw PackageImportError.badJSON }
            }
        case 34:
            _ = try stringToken()
        default:
            let start = i
            while i < bytes.count && ![UInt8(9),10,13,32,44,93,125].contains(bytes[i]) { i += 1 }
            guard i > start else { throw PackageImportError.badJSON }
        }
    }
}

enum PackageImport {
    static let limit = 1_048_576

    static func read(_ url: URL) throws -> ComponentPackage {
        let ext = url.pathExtension.lowercased()
        guard ext == "wpack" || ext == "json" else { throw PackageImportError.unsupported }
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw PackageImportError.notFile }
        if let size = values.fileSize, size > limit { throw PackageImportError.tooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while data.count <= limit {
            guard let chunk = try handle.read(upToCount: min(65_536, limit + 1 - data.count)), !chunk.isEmpty else { break }
            data.append(chunk)
        }
        return try decode(data)
    }

    static func decode(_ data: Data) throws -> ComponentPackage {
        guard data.count <= limit else { throw PackageImportError.tooLarge }
        var gate = JSONGate(data)
        try gate.inspect()
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PackageImportError.badJSON
        }
        // Codable deliberately ignores unknown keys. The importer does not.
        try keys(object, ["schemaVersion","id","version","name","summary","parameters","template","poster"], "package")
        guard let parameters = object["parameters"] as? [[String:Any]],
              let template = object["template"] as? [String:Any], parameters.count <= HostLimits.maxParameters else {
            throw PackageImportError.invalidPackage
        }
        for (index, def) in parameters.enumerated() {
            let path = "parameters[\(index)]"
            try keys(def, ["id","key","label","type","defaultValue","allowsGlobal","constraint"], path)
            try valueKeys(def["defaultValue"], path + ".defaultValue")
            if let constraint = def["constraint"] as? [String:Any] {
                try keys(constraint, ["required","maxLength","minimum","maximum","step","options"], path + ".constraint")
            } else { throw PackageImportError.badJSON }
        }
        let slots = ["title","metric","subtitle","footer","accent","background","intensity","animated"]
        try keys(template, Set(slots + ["kind"]), "template")
        for slot in slots {
            guard let bind = template[slot] as? [String:Any] else { throw PackageImportError.badJSON }
            try keys(bind, ["parameterID","fallback"], "template." + slot)
            try valueKeys(bind["fallback"], "template." + slot + ".fallback")
        }
        let package = try JSONDecoder().decode(ComponentPackage.self, from: data)
        guard package.schemaVersion == 1, package.version >= 1,
              !package.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              package.name.count <= 48, package.summary.count <= 160 else { throw PackageImportError.invalidPackage }
        if let poster = package.poster { try checkPoster(poster) }
        try SchemaValidator.package(package)
        return package
    }

    private static func keys(_ object: [String:Any], _ allowed: Set<String>, _ path: String) throws {
        if let unexpected = object.keys.sorted().first(where: { !allowed.contains($0) }) {
            throw PackageImportError.unknownField(path + "." + unexpected)
        }
    }
    private static func valueKeys(_ object: Any?, _ path: String) throws {
        guard let def = object as? [String:Any] else { throw PackageImportError.badJSON }
        try keys(def, ["type","text","number","bool"], path)
    }
    static func checkPoster(_ data: Data) throws {
        guard !data.isEmpty, data.count <= 262_144,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetCount(source) == 1,
              let type = CGImageSourceGetType(source) as String?,
              type == UTType.jpeg.identifier || type == UTType.png.identifier,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, [kCGImageSourceShouldCache:false] as CFDictionary) as? [CFString:Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0, width <= 768, height <= 768, width * height <= 400_000 else {
            throw PackageImportError.badPoster
        }
    }
    static func loadSample(_ name: String) throws -> ComponentPackage {
        guard ["Piggy","Penguin","Otter"].contains(name),
              let url = Bundle.main.url(forResource: name, withExtension: "wpack") else { throw PackageImportError.notFile }
        var p = try read(url)
        p.id = UUID() // each explicit template creation becomes a new project, never overwrites
        return p
    }
    static func encoded(_ package: ComponentPackage) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(package)
        guard data.count <= limit else { throw PackageImportError.tooLarge }
        return data
    }
    static func blank(name: String) -> ComponentPackage {
        func definition(_ id: String,_ label: String,_ v: ParameterValue,_ global: Bool = false) -> ParameterDefinition {
            ParameterDefinition(id:id,key:String(id.split(separator:".").last ?? "value"),label:label,type:v.type,defaultValue:v,allowsGlobal:global,constraint:ParameterConstraint(maxLength:id == "scene.metric" ? 36 : nil))
        }
        let definitions = [
            definition("scene.title","顶部标题",.string("我的组件")),
            definition("scene.metric","主要内容",.string("你好")),
            definition("scene.subtitle","辅助信息",.string("本地声明式组件")),
            definition("scene.footer","底部说明",.string("静态预览")),
            definition("shared.accent","文字颜色",.hexColor("#EEF6FF"),true),
            definition("shared.background","背景颜色",.hexColor("#30547D"),true)
        ]
        func binding(_ i: Int) -> BindingSpec { BindingSpec(parameterID: definitions[i].id, fallback: definitions[i].defaultValue) }
        return ComponentPackage(schemaVersion:1,id:UUID(),version:1,name:name,summary:"用户新建 · 本地声明式包",parameters:definitions,template:RenderTemplate(kind:.metric,title:binding(0),metric:binding(1),subtitle:binding(2),footer:binding(3),accent:binding(4),background:binding(5),intensity:BindingSpec(parameterID:nil,fallback:.choice("medium")),animated:BindingSpec(parameterID:nil,fallback:.flag(false))),poster:nil)
    }
}

struct WidgetPackageDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.widgetPackage,.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw PackageImportError.notFile }
        _ = try PackageImport.decode(bytes)
        self.data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
