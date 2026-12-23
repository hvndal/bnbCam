import CryptoKit
import Foundation
import Security

/// Hardware-backed ECDSA P-256 signer using Apple's Secure Enclave (with Keychain + in-memory
/// fallback when running on devices/simulators without Secure Enclave or Keychain entitlements).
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

    private enum SigningKey {
        case secureEnclave(SecureEnclave.P256.Signing.PrivateKey)
        case software(P256.Signing.PrivateKey)

        var hardwareBacked: Bool {
            if case .secureEnclave = self { return true }
            return false
        }

        var publicKeyX963Base64: String {
            switch self {
            case .secureEnclave(let key):
                return key.publicKey.x963Representation.base64EncodedString()
            case .software(let key):
                return key.publicKey.x963Representation.base64EncodedString()
            }
        }

        func signature(for data: Data) throws -> Data {
            switch self {
            case .secureEnclave(let key):
                return try key.signature(for: data).derRepresentation
            case .software(let key):
                return try key.signature(for: data).derRepresentation
            }
        }
    }

    private static let keyTag = "com.beforecam.app.forensic.signingkey.v1"
    private static let lock = NSLock()
    private static var cachedKey: SigningKey?

    /// Atomically resolves the persistent signing key once, lets the caller construct the canonical
    /// payload containing that exact public key, and returns the ECDSA P-256 signature bundle.
    static func signCanonical(_ makePayload: (_ publicKeyX963Base64: String, _ hardwareBacked: Bool) -> Data) -> SignatureBundle? {
        guard let key = resolveKey() else { return nil }
        let pub = key.publicKeyX963Base64
        let hw = key.hardwareBacked
        let payload = makePayload(pub, hw)
        guard let sigDER = try? key.signature(for: payload) else { return nil }
        return SignatureBundle(
            publicKeyX963Base64: pub,
            signatureDERBase64: sigDER.base64EncodedString(),
            hardwareBacked: hw
        )
    }

    /// Loads (or creates) the signing key ahead of the first photo so sealing is instant.
    /// Used as the launch readiness check. Returns true when the key is ready, and whether it is hardware backed.
    @discardableResult
    static func warmUp() -> (ready: Bool, hardwareBacked: Bool) {
        guard let key = resolveKey() else { return (false, false) }
        return (true, key.hardwareBacked)
    }

    /// Signs arbitrary canonical payload data with the device's persistent signing key.
    static func sign(_ payload: Data) -> SignatureBundle? {
        signCanonical { _, _ in payload }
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

    // MARK: - Key Lifecycle

    private static func resolveKey() -> SigningKey? {
        lock.lock()
        defer { lock.unlock() }
        if let cachedKey { return cachedKey }

        if SecureEnclave.isAvailable, let seKey = loadOrCreateSecureEnclaveKey() {
            let wrapped = SigningKey.secureEnclave(seKey)
            cachedKey = wrapped
            return wrapped
        }
        let swKey = loadOrCreateSoftwareKey()
        let wrapped = SigningKey.software(swKey)
        cachedKey = wrapped
        return wrapped
    }

    private static func loadOrCreateSecureEnclaveKey() -> SecureEnclave.P256.Signing.PrivateKey? {
        if let stored = loadKeychainBlob(account: keyTag + ".se"),
           let existing = try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: stored) {
            return existing
        }
        guard let created = try? SecureEnclave.P256.Signing.PrivateKey() else { return nil }
        saveKeychainBlob(created.dataRepresentation, account: keyTag + ".se")
        return created
    }

    private static func loadOrCreateSoftwareKey() -> P256.Signing.PrivateKey {
        if let stored = loadKeychainBlob(account: keyTag + ".sw"),
           let existing = try? P256.Signing.PrivateKey(rawRepresentation: stored) {
            return existing
        }
        let created = P256.Signing.PrivateKey()
        saveKeychainBlob(created.rawRepresentation, account: keyTag + ".sw")
        return created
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
