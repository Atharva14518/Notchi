import Foundation

/// Generated, valid files in the test's temporary directory. Never committed.
enum LargeFileFixtures {
    static func pdf(at url: URL, megabytes: Int) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let file = try FileHandle(forWritingTo: url); defer { try? file.close() }
        var offsets: [Int: UInt64] = [:]
        func write(_ text: String) throws { try file.write(contentsOf: Data(text.utf8)) }
        func object(_ number: Int, _ body: String) throws {
            offsets[number] = try file.offset(); try write("\(number) 0 obj\n\(body)\nendobj\n")
        }
        try write("%PDF-1.4\n% Notchi synthetic stress document\n")
        try object(1, "<< /Type /Catalog /Pages 2 0 R >>")
        var pixels = Data(count: 1_000_000)
        pixels.withUnsafeMutableBytes { (p: UnsafeMutableRawBufferPointer) in
            var r: UInt32 = 4721
            for i in 0..<p.count { r = 1664525 &* r &+ 1013904223; p[i] = UInt8(truncatingIfNeeded: (r >> 27) + UInt32((i / 1000 + i % 1000) / 8)) }
        }
        for page in 0..<megabytes {
            try Task.checkCancellation()
            let number = 3 + page * 3
            try object(number, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 600] /Resources << /XObject << /Im \(number+1) 0 R >> >> /Contents \(number+2) 0 R >>")
            offsets[number+1] = try file.offset()
            try write("\(number+1) 0 obj\n<< /Type /XObject /Subtype /Image /Width 1000 /Height 1000 /ColorSpace /DeviceGray /BitsPerComponent 8 /Length \(pixels.count) >>\nstream\n")
            // Distinct images avoid object deduplication hiding the input size.
            for i in 0..<256 { pixels[i] = UInt8(truncatingIfNeeded: i + page) }
            try file.write(contentsOf: pixels); try write("\nendstream\nendobj\n")
            let commands = "q 600 0 0 600 0 0 cm /Im Do Q\n"
            try object(number+2, "<< /Length \(commands.utf8.count) >>\nstream\n\(commands)endstream")
        }
        let kids = (0..<megabytes).map { "\(3+$0*3) 0 R" }.joined(separator: " ")
        try object(2, "<< /Type /Pages /Count \(megabytes) /Kids [\(kids)] >>")
        let xref = try file.offset(), count = 3 + megabytes * 3
        try write("xref\n0 \(count)\n0000000000 65535 f \n")
        for i in 1..<count { try write(String(format: "%010llu 00000 n \n", offsets[i]!)) }
        try write("trailer\n<< /Size \(count) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n")
    }

    static func image(at url: URL, megabytes: Int) throws {
        let width = megabytes <= 50 ? 5000 : (megabytes <= 200 ? 10000 : 20000)
        let height = (megabytes * 1_000_000 - 256) / (width * 3), size = width * height * 3
        var header = Data()
        func u16(_ n: UInt16) { var value = n.littleEndian; withUnsafeBytes(of: &value) { header.append(contentsOf: $0) } }
        func u32(_ n: UInt32) { var value = n.littleEndian; withUnsafeBytes(of: &value) { header.append(contentsOf: $0) } }
        header.append(Data("II".utf8)); u16(42); u32(8); u16(10)
        let entries: [(UInt16, UInt16, UInt32, UInt32)] = [
            (256,4,1,UInt32(width)), (257,4,1,UInt32(height)), (258,3,3,134),
            (259,3,1,1), (262,3,1,2), (273,4,1,256), (277,3,1,3),
            (278,4,1,UInt32(height)), (279,4,1,UInt32(size)), (284,3,1,1)
        ]
        for (tag, type, count, value) in entries { u16(tag); u16(type); u32(count); u32(value) }
        u32(0); u16(8); u16(8); u16(8)
        header.append(Data(count: 256 - header.count))
        FileManager.default.createFile(atPath: url.path, contents: header)
        let file = try FileHandle(forWritingTo: url); defer { try? file.close() }; try file.seekToEnd()
        var block = Data(count: 1024 * 1024)
        block.withUnsafeMutableBytes { (p: UnsafeMutableRawBufferPointer) in
            for i in 0..<p.count { p[i] = UInt8(truncatingIfNeeded: (i / 3 / 128) + (i % 3) * 63) }
        }
        var remaining = size
        while remaining > 0 { try Task.checkCancellation(); let count = min(remaining, block.count); try file.write(contentsOf: block.prefix(count)); remaining -= count }
    }

    static func video(at url: URL) throws {
        let process = Process()
        // Test-only system tool supplies lavfi; never copied into Notchi.
        process.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
        process.arguments = ["-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc2=size=1920x1080:rate=30", "-frames:v", "322", "-c:v", "rawvideo", "-pix_fmt", "yuv420p", "-y", url.path]
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        try process.run(); process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ActionError.failed("Video fixture generation failed") }
    }
}
