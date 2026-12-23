// Prints the public half of the private update key in UPDATE_KEY. Both are base64, as Sparkle has them.
import CryptoKit
import Foundation

let text = (ProcessInfo.processInfo.environment["UPDATE_KEY"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
guard let seed = Data(base64Encoded: text), seed.count == 32, let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else {
    FileHandle.standardError.write(Data("UPDATE_KEY isn't a key. See docs/RELEASING.md.\n".utf8))
    exit(1)
}
print(key.publicKey.rawRepresentation.base64EncodedString())
