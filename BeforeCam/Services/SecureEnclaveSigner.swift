import CryptoKit
import Foundation
import Security

/// Hardware-backed ECDSA P-256 signer using Apple's Secure Enclave (with Keychain fallback
/// when running on devices/simulators without Secure Enclave).
///
/// Each sealed photo's canonical forensic payload (including raw sensor SHA-256, UTC time,
/// monotonic boot uptime, GPS, compass, real lens/exposure optics, and chain link) is signed
/// with a non-exportable device hardware key so AI-generated or edited images cannot forge a valid seal.
enum SecureEnclaveSigner {
    struct SignatureBundle {
        let publicKeyX963Base64: String
        let signatureDERBase64: String
        let hardwareBacked: Bool
    }

    private static let keyTag = "com.beforecam.app.forensic.signingkey.v1"

    /// Signs arbitrary canonical payload data with the device's persistent signing key.
    static func sign(_ payload: Data) -> SignatureBundle? {
        if SecureEnclave.isAvailable, let bundle = signWithSecureEnclave(payload) {
            return bundle
        }
        return signWithKeychainFallback(payload)
    }

    /// Cryptographically verifies an ECDSA P-256 signature against an embedded x963 public key.
    static func verify(payload: Data, publicKeyX963Base64: String, signatureDERBase64: String) -> Bool {
        guard let pubData = Data(base64Encoded: publicKeyX963Base64),
              let sigData = Data(base64Encoded: signatureDERBase64),
              let publicKey = try? P256.Signing.PublicKey(x963Representation: pubData),
              let signature = try? P256.Signing.ECDSASignature(derRepresentation: sigData) else {
            return false
        }
        return publicKey.isValidSignature(signature, for: payload)
    }

    // MARK: - Secure Enclave

    private static func signWithSecureEnclave(_ payload: Data) -> SignatureBundle? {
        do {
            let privateKey = try loadOrCreateSecureEnclaveKey()
            let signature = try privateKey.signature(for: payload)
            return SignatureBundle(
                publicKeyX963Base64: privateKey.publicKey.x963Representation.base64EncodedString(),
                signatureDERBase64: signature.derRepresentation.base64EncodedString(),
                hardwareBacked: true
            )
        } catch {
            return nil
        }
    }

    private static func loadOrCreateSecureEnclaveKey() throws -> SecureEnclave.P256.Signing.PrivateKey {
        if let stored = loadKeychainBlob(account: keyTag + ".se"),
           let existing = try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: stored) {
            return existing
        }
        let created = try SecureEnclave.P256.Signing.PrivateKey()
        saveKeychainBlob(created.dataRepresentation, account: keyTag + ".se")
        return created
    }

    // MARK: - Keychain P-256 Fallback (Simulator / non-SE environments)

    private static func signWithKeychainFallback(_ payload: Data) -> SignatureBundle? {
        do {
            let privateKey: P256.Signing.PrivateKey
            if let stored = loadKeychainBlob(account: keyTag + ".sw"),
               let existing = try? P256.Signing.PrivateKey(rawRepresentation: stored) {
                privateKey = existing
            } else {
                privateKey = P256.Signing.PrivateKey()
                saveKeychainBlob(privateKey.rawRepresentation, account: keyTag + ".sw")
            }
            let signature = try privateKey.signature(for: payload)
            return SignatureBundle(
                publicKeyX963Base64: privateKey.publicKey.x963Representation.base64EncodedString(),
                signatureDERBase64: signature.derRepresentation.base64EncodedString(),
                hardwareBacked: false
            )
        } catch {
            return nil
        }
    }

    // MARK: - Minimal Keychain Helpers

    private static func loadKeychainBlob(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.beforecam.app.keys",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func saveKeychainBlob(_ data: Data, account: String) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.beforecam.app.keys",
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(addQuery as CFDictionary, nil)
    }
}
