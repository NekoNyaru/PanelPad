import AppKit

// 배포용 디스크 이미지에 넣을 인터넷 바로가기를 만든다. 두 번 누르면 기본 브라우저로 주소가 열린다.
//   swift tools/dmg-link.swift <만들 파일> <주소> <아이콘 PNG>
//
// 창에서는 아이콘만 보이게 하려고 파일 이름을 빈칸 하나로 하고 확장자도 붙이지 않는다(Finder 는 파일 이름을 늘 그린다).
// 확장자 .webloc 이 없어도 인터넷 바로가기로 알아보도록, 그 파일의 옛 종류 코드('ilht')를 적어 둔다.

func code(_ text: String) -> NSNumber { NSNumber(value: text.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }) }

guard CommandLine.arguments.count == 4 else {
    FileHandle.standardError.write(Data("usage: dmg-link <file> <url> <icon png>\n".utf8))
    exit(2)
}
let path = CommandLine.arguments[1], address = CommandLine.arguments[2]
guard let icon = NSImage(contentsOfFile: CommandLine.arguments[3]),
      let data = try? PropertyListSerialization.data(fromPropertyList: ["URL": address], format: .xml, options: 0),
      FileManager.default.createFile(atPath: path, contents: data) else {
    FileHandle.standardError.write(Data("dmg-link: could not create \(path)\n".utf8))
    exit(1)
}
do {
    try FileManager.default.setAttributes([.hfsTypeCode: code("ilht"), .hfsCreatorCode: code("MACS")], ofItemAtPath: path)
} catch {
    FileHandle.standardError.write(Data("dmg-link: could not set the file type: \(error.localizedDescription)\n".utf8))
    exit(1)
}
icon.size = NSSize(width: 512, height: 512)
guard NSWorkspace.shared.setIcon(icon, forFile: path, options: []) else {
    FileHandle.standardError.write(Data("dmg-link: could not set the icon\n".utf8))
    exit(1)
}
