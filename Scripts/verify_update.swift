import Foundation
import CryptoKit
// Public data only. Verify against the key embedded in the application, not a
// private keychain item, so a wrong signing account cannot pass release checks.
guard CommandLine.arguments.count == 4,
      let key = Data(base64Encoded: CommandLine.arguments[1]),
      let signature = Data(base64Encoded: CommandLine.arguments[2]) else { exit(2) }
let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: key)
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]), options: .mappedIfSafe)
guard publicKey.isValidSignature(signature, for: data) else {
    fputs("Update signature does not match the embedded public key.\n", stderr); exit(1)
}
print("EdDSA signature verified against the app's embedded key.")
