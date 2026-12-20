import Foundation
import KakimoKit

// Bundled in the app at Contents/Helpers/kakimo. It cannot sit in Contents/MacOS: on a
// case-insensitive volume `kakimo` would collide with the app's own `Kakimo` executable.

let arguments = Array(CommandLine.arguments.dropFirst())

guard let command = arguments.first, command != "--help", command != "-h" else {
  print(ExportCommand.usage)
  exit(arguments.isEmpty ? 2 : 0)
}
guard command == "export" else {
  FileHandle.standardError.write(Data("Unknown command \(command).\n\(ExportCommand.usage)\n".utf8))
  exit(2)
}
do {
  try ExportCommand.run(arguments: Array(arguments.dropFirst()))
} catch {
  FileHandle.standardError.write(Data("kakimo: \(error)\n".utf8))
  exit(1)
}
