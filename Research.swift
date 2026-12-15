import Foundation
import CryptoKit
import JavaScriptCore

enum Research {
    static func join(_ parts:[String]) -> String {
        var output = ""
        for part in parts where !part.isEmpty {
            if let last = output.last, !last.isNewline { output += "\n\n" }
            output += part
        }
        return output
    }

    static func sections(_ source: String) -> [String] {
        var result = [String](), current = "", fence = ""
        var metadata = source.hasPrefix("---\n") || source.hasPrefix("---\r\n")
        for line in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let s = String(line.element)
            if metadata {
                if line.offset > 0 && s == "---" { metadata = false }
            } else {
                let trimmed = s.trimmingCharacters(in: .whitespaces)
                if !fence.isEmpty {
                    if trimmed.hasPrefix(fence) && trimmed.allSatisfy({$0 == fence.first}) { fence = "" }
                } else if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                    fence = String(trimmed.prefix(while: {$0 == trimmed.first}))
                } else if s.hasPrefix("# ") && !current.isEmpty {
                    result.append(current)
                    current = ""
                }
            }
            current += s
            if let newline = line.element.endIndex < source.endIndex ? source[line.element.endIndex] : nil { current.append(newline) }
        }
        result.append(current)
        return result
    }

    struct Problem: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    static func rows(_ input: String, separator: Character) throws -> [[String]] {
        var result = [[String]](), row = [String](), field = "", quoted = false, closed = false
        var chars = input.drop(while: {$0 == "\u{feff}"})[...]
        while let c = chars.popFirst() {
            if quoted {
                if c == "\"" {
                    if chars.first == "\"" { chars.removeFirst(); field.append(c) }
                    else { quoted = false; closed = true }
                } else { field.append(c) }
            } else if c == separator || c.isNewline {
                row.append(field)
                field = ""; closed = false
                if c.isNewline { result.append(row); row = [] }
            } else if c == "\"" && field.isEmpty && !closed { quoted = true }
            else if closed || c == "\"" { throw Problem("Unexpected character in quoted field.") }
            else { field.append(c) }
        }
        if quoted { throw Problem("Unclosed quote in data.") }
        if !row.isEmpty || !field.isEmpty || closed { result.append(row + [field]) }
        guard let first = result.first, !first.isEmpty, result.allSatisfy({$0.count == first.count}) else {
            throw Problem("Expected a header and rows of equal width.")
        }
        return result
    }

    static func table(_ rows: [[String]]) -> String {
        guard let first = rows.first else { return "" }
        var lines = rows.map { row in
            "| " + row.map { cell in
                cell.map { c in
                    if c.isNewline { return "<br>" }
                    if "\\|`*_[]<>!~&".contains(c) { return "&#\(c.asciiValue!);" }
                    return String(c)
                }.joined()
            }.joined(separator: " | ") + " |"
        }
        lines.insert("| " + Array(repeating: "---", count: first.count).joined(separator: " | ") + " |", at: 1)
        return lines.joined(separator: "\n")
    }

    static func evidence(_ url: URL) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.fileSizeKey,.isRegularFileKey])
        guard info.isRegularFile == true, let size = info.fileSize, size <= 16_777_216 else { throw Problem("Select a regular file up to 16 MB.") }
        let data = try Data(contentsOf: url)
        let hash = SHA256.hash(data: data).map { String(format:"%02x",$0) }.joined()
        var output = table([["Source","Bytes","SHA-256"],[url.lastPathComponent,String(data.count),hash]])
        let ext = url.pathExtension.lowercased()
        if ["csv","tsv"].contains(ext) {
            guard data.count <= 250000, let text = String(data:data,encoding:.utf8) else { throw Problem("Tables require UTF-8 and at most 250 KB.") }
            output += "\n\n" + table(try rows(text, separator: ext == "csv" ? "," : "\t"))
        }
        return output
    }

    static func checkJS(_ code:String) -> String {
        guard let context = JSGlobalContextCreate(nil) else { return "JavaScript parser unavailable" }
        defer { JSGlobalContextRelease(context) }
        let script = JSStringCreateWithCFString(code as CFString)
        defer { JSStringRelease(script) }
        var error: JSValueRef?
        if JSCheckScriptSyntax(context,script,nil,1,&error) { return "JavaScript syntax accepted • script mode" }
        guard let error, let message = JSValueToStringCopy(context,error,nil) else { return "Invalid JavaScript" }
        defer { JSStringRelease(message) }
        return JSStringCopyCFString(nil,message) as String
    }
}

#if os(macOS)
enum SwiftService {
    static func inspect(_ code:String) throws -> String {
        let process = Process(), input = Pipe(), output = Pipe()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:folder) }
        process.executableURL = URL(fileURLWithPath:"/usr/bin/sourcekit-lsp")
        process.currentDirectoryURL = folder
        process.standardInput = input; process.standardOutput = output; process.standardError = FileHandle.nullDevice
        try process.run()
        let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline:.now()+12,execute:timer)
        defer { timer.cancel(); try? input.fileHandleForWriting.close(); if process.isRunning { process.terminate() } }
        typealias Object = [String:Any]
        func send(_ method:String,_ params:Object,_ id:Int? = nil) throws {
            var request:Object = ["jsonrpc":"2.0","method":method,"params":params]
            if let id { request["id"] = id }
            let data = try JSONSerialization.data(withJSONObject:request)
            try input.fileHandleForWriting.write(contentsOf:Data("Content-Length: \(data.count)\r\n\r\n".utf8)+data)
        }
        func receive(_ id:Int) throws -> Object {
            let stream = output.fileHandleForReading
            while true {
                var header = Data()
                while !header.suffix(4).elementsEqual([13,10,13,10]) {
                    guard let byte = try stream.read(upToCount:1), !byte.isEmpty, header.count < 8192 else { throw Research.Problem("SourceKit stopped or timed out.") }
                    header += byte
                }
                guard let length = Int(String(decoding:header,as:UTF8.self).split(whereSeparator: \.isWhitespace).dropFirst().first ?? ""), length > 0, length < 8000000 else { throw Research.Problem("Unexpected server response.") }
                var data = Data()
                while data.count < length {
                    guard let chunk = try stream.read(upToCount:length-data.count), !chunk.isEmpty else { throw Research.Problem("Incomplete response.") }
                    data += chunk
                }
                if let obj = try JSONSerialization.jsonObject(with:data) as? Object, obj["id"] as? Int == id { return obj }
            }
        }
        try send("initialize",["processId":ProcessInfo.processInfo.processIdentifier,"rootUri":folder.absoluteString,"capabilities":["textDocument":["documentSymbol":["hierarchicalDocumentSymbolSupport":true]]]],1)
        _ = try receive(1)
        try send("initialized",[:])
        let uri = folder.appendingPathComponent("Note.swift").absoluteString
        try send("textDocument/didOpen",["textDocument":["uri":uri,"languageId":"swift","version":1,"text":code]])
        try send("textDocument/documentSymbol",["textDocument":["uri":uri]],2)
        let response = try receive(2)
        guard let symbols = response["result"] as? [Object] else { throw Research.Problem("No symbol response from SourceKit.") }
        return "Swift • " + (symbols.isEmpty ? "No declarations" : symbols.compactMap{$0["name"] as? String}.joined(separator:", "))
    }
}
#endif
