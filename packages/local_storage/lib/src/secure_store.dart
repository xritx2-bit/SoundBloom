import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'database.dart';

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;

  external Pointer<Uint8> pbData;
}

typedef _CryptProtectNative = Int32 Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Utf16> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  Uint32 dwFlags,
  Pointer<_DataBlob> pDataOut,
);
typedef _CryptProtectDart = int Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Utf16> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  int dwFlags,
  Pointer<_DataBlob> pDataOut,
);

typedef _CryptUnprotectNative = Int32 Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Pointer<Utf16>> ppszDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  Uint32 dwFlags,
  Pointer<_DataBlob> pDataOut,
);
typedef _CryptUnprotectDart = int Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Pointer<Utf16>> ppszDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  int dwFlags,
  Pointer<_DataBlob> pDataOut,
);

typedef _LocalFreeNative = Pointer<Void> Function(Pointer<Void> hMem);
typedef _LocalFreeDart = Pointer<Void> Function(Pointer<Void> hMem);

/// Hardware/OS-backed Windows DPAPI protector using `Crypt32.dll`
/// (`CryptProtectData` / `CryptUnprotectData` scoped to the signed-in Windows user).
class WindowsDpapiCipher {
  WindowsDpapiCipher._(
    this._protect,
    this._unprotect,
    this._localFree,
  );

  static const int _cryptProtectUiForbidden = 0x1;
  static const String _entropyTag = 'SoundBloom.CredentialVault.v1';

  final _CryptProtectDart _protect;
  final _CryptUnprotectDart _unprotect;
  final _LocalFreeDart _localFree;

  static WindowsDpapiCipher? tryOpen() {
    if (!Platform.isWindows) return null;
    try {
      final crypt32 = DynamicLibrary.open('crypt32.dll');
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final protect = crypt32.lookupFunction<_CryptProtectNative, _CryptProtectDart>(
        'CryptProtectData',
      );
      final unprotect =
          crypt32.lookupFunction<_CryptUnprotectNative, _CryptUnprotectDart>(
        'CryptUnprotectData',
      );
      final localFree = kernel32.lookupFunction<_LocalFreeNative, _LocalFreeDart>(
        'LocalFree',
      );
      return WindowsDpapiCipher._(protect, unprotect, localFree);
    } catch (_) {
      return null;
    }
  }

  Uint8List protect(Uint8List plaintext) {
    final inPtr = calloc<Uint8>(plaintext.length);
    inPtr.asTypedList(plaintext.length).setAll(0, plaintext);

    final entropyBytes = utf8.encode(_entropyTag);
    final entropyBuf = calloc<Uint8>(entropyBytes.length);
    entropyBuf.asTypedList(entropyBytes.length).setAll(0, entropyBytes);

    final inBlob = calloc<_DataBlob>();
    final entropyBlob = calloc<_DataBlob>();
    final outBlob = calloc<_DataBlob>();
    final descr = 'SoundBloom Credential'.toNativeUtf16();

    try {
      inBlob.ref.cbData = plaintext.length;
      inBlob.ref.pbData = inPtr;
      entropyBlob.ref.cbData = entropyBytes.length;
      entropyBlob.ref.pbData = entropyBuf;

      final ok = _protect(
        inBlob,
        descr,
        entropyBlob,
        nullptr,
        nullptr,
        _cryptProtectUiForbidden,
        outBlob,
      );
      if (ok == 0 || outBlob.ref.pbData == nullptr) {
        throw StateError('CryptProtectData failed.');
      }
      final cipher = Uint8List.fromList(
        outBlob.ref.pbData.asTypedList(outBlob.ref.cbData),
      );
      return cipher;
    } finally {
      inPtr.asTypedList(plaintext.length).fillRange(0, plaintext.length, 0);
      if (outBlob.ref.pbData != nullptr) {
        _localFree(outBlob.ref.pbData.cast<Void>());
      }
      calloc.free(descr);
      calloc.free(outBlob);
      calloc.free(entropyBlob);
      calloc.free(inBlob);
      calloc.free(entropyBuf);
      calloc.free(inPtr);
    }
  }

  Uint8List unprotect(Uint8List ciphertext) {
    final inPtr = calloc<Uint8>(ciphertext.length);
    inPtr.asTypedList(ciphertext.length).setAll(0, ciphertext);

    final entropyBytes = utf8.encode(_entropyTag);
    final entropyBuf = calloc<Uint8>(entropyBytes.length);
    entropyBuf.asTypedList(entropyBytes.length).setAll(0, entropyBytes);

    final inBlob = calloc<_DataBlob>();
    final entropyBlob = calloc<_DataBlob>();
    final outBlob = calloc<_DataBlob>();

    try {
      inBlob.ref.cbData = ciphertext.length;
      inBlob.ref.pbData = inPtr;
      entropyBlob.ref.cbData = entropyBytes.length;
      entropyBlob.ref.pbData = entropyBuf;

      final ok = _unprotect(
        inBlob,
        nullptr,
        entropyBlob,
        nullptr,
        nullptr,
        _cryptProtectUiForbidden,
        outBlob,
      );
      if (ok == 0 || outBlob.ref.pbData == nullptr) {
        throw StateError('CryptUnprotectData failed.');
      }
      final plain = Uint8List.fromList(
        outBlob.ref.pbData.asTypedList(outBlob.ref.cbData),
      );
      return plain;
    } finally {
      if (outBlob.ref.pbData != nullptr) {
        outBlob.ref.pbData.asTypedList(outBlob.ref.cbData).fillRange(
              0,
              outBlob.ref.cbData,
              0,
            );
        _localFree(outBlob.ref.pbData.cast<Void>());
      }
      calloc.free(outBlob);
      calloc.free(entropyBlob);
      calloc.free(inBlob);
      calloc.free(entropyBuf);
      calloc.free(inPtr);
    }
  }
}

/// Encrypted credential & token store backed by Windows DPAPI + local SQLite.
/// Never stores plaintext OAuth tokens, refresh tokens, or provider credentials.
class SoundBloomSecretStore {
  SoundBloomSecretStore({
    required SoundBloomDatabase database,
    WindowsDpapiCipher? dpapi,
  })  : _db = database,
        _dpapi = dpapi ?? WindowsDpapiCipher.tryOpen();

  final SoundBloomDatabase _db;
  final WindowsDpapiCipher? _dpapi;
  final Map<String, String> _ephemeralMemoryStore = <String, String>{};

  static const String _prefixDpapi = 'dpapi_v1:';

  void writeSecret(String key, String plaintext) {
    final safeKey = key.trim();
    if (safeKey.isEmpty || safeKey.length > 128) {
      throw ArgumentError('Invalid secret key');
    }
    if (plaintext.isEmpty) {
      deleteSecret(safeKey);
      return;
    }
    final cipher = _dpapi;
    if (cipher != null) {
      final rawBytes = Uint8List.fromList(utf8.encode(plaintext));
      final protectedBytes = cipher.protect(rawBytes);
      rawBytes.fillRange(0, rawBytes.length, 0);
      _db.setEncryptedSecret(safeKey, '$_prefixDpapi${base64Encode(protectedBytes)}');
    } else {
      // Non-Windows fallback until Android Keystore / iOS Keychain bridges are attached:
      // keep secrets strictly ephemeral in memory and never persist plaintext to SQLite.
      _ephemeralMemoryStore[safeKey] = plaintext;
    }
  }

  String? readSecret(String key) {
    final safeKey = key.trim();
    if (safeKey.isEmpty) return null;
    final stored = _db.getEncryptedSecret(safeKey);
    if (stored != null && stored.startsWith(_prefixDpapi)) {
      final cipher = _dpapi;
      if (cipher == null) return null;
      final payload = base64Decode(stored.substring(_prefixDpapi.length));
      final plainBytes = cipher.unprotect(Uint8List.fromList(payload));
      final value = utf8.decode(plainBytes);
      plainBytes.fillRange(0, plainBytes.length, 0);
      return value;
    }
    return _ephemeralMemoryStore[safeKey];
  }

  void deleteSecret(String key) {
    final safeKey = key.trim();
    _ephemeralMemoryStore.remove(safeKey);
    _db.deleteEncryptedSecret(safeKey);
  }

  void clearAll() {
    _ephemeralMemoryStore.clear();
    _db.clearEncryptedSecrets();
  }
}
