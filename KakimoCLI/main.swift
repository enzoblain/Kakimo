import Foundation
import KakimoKit

// Bundled in the app at Contents/Helpers/kakimo. It cannot sit in Contents/MacOS: on a
// case-insensitive volume `kakimo` would collide with the app's own `Kakimo` executable.

let status = CommandLineTool.run(
  Array(CommandLine.arguments.dropFirst()),
  standardOutput: { FileHandle.standardOutput.write(Data($0.utf8)) },
  standardError: { FileHandle.standardError.write(Data($0.utf8)) })
exit(status.rawValue)
