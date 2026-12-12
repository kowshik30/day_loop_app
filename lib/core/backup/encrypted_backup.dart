import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

const backupMagic = 'dayloop-encrypted-backup';
const backupIterations = 600000;
Map<String, dynamic> _header() => {
  'format': backupMagic,
  'version': 1,
  'schema': 2,
  'kdf': 'PBKDF2-HMAC-SHA256',
  'iterations': backupIterations,
};
List<int> _random(int size) {
  final random = Random.secure();
  return List.generate(size, (_) => random.nextInt(256));
}

Future<SecretKey> _key(String password, List<int> salt) => DartPbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: backupIterations,
  bits: 256,
).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
Future<Uint8List> encryptBackup(Map<String, dynamic> input) async {
  final plain = input['plain'] as Uint8List,
      password = input['password'] as String;
  if (password.length < 12 || password.length > 1024) {
    throw const FormatException('Use a backup password of 12–1024 characters.');
  }
  if (plain.length > 64 * 1024 * 1024) {
    throw const FormatException('Backup exceeds the 64 MB limit.');
  }
  final salt = _random(16), nonce = _random(12), header = _header();
  final box = await DartAesGcm.with256bits().encrypt(
    plain,
    secretKey: await _key(password, salt),
    nonce: nonce,
    aad: utf8.encode(jsonEncode(header)),
  );
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        ...header,
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
        'ciphertext': base64Encode(box.cipherText),
        'tag': base64Encode(box.mac.bytes),
      }),
    ),
  );
}

Future<String> decryptBackup(Map<String, dynamic> input) async {
  final envelope = Map<String, dynamic>.from(input['envelope']),
      password = input['password'] as String;
  if (password.isEmpty || password.length > 1024) {
    throw const FormatException('Enter your backup password.');
  }
  for (final entry in _header().entries) {
    if (envelope[entry.key] != entry.value) {
      throw const FormatException('Unsupported encrypted backup format.');
    }
  }
  try {
    final salt = base64Decode(envelope['salt']),
        nonce = base64Decode(envelope['nonce']),
        tag = base64Decode(envelope['tag']),
        cipher = base64Decode(envelope['ciphertext']);
    if (salt.length != 16 ||
        nonce.length != 12 ||
        tag.length != 16 ||
        cipher.length > 64 * 1024 * 1024) {
      throw const FormatException('Invalid encrypted backup.');
    }
    final plain = await DartAesGcm.with256bits().decrypt(
      SecretBox(cipher, nonce: nonce, mac: Mac(tag)),
      secretKey: await _key(password, salt),
      aad: utf8.encode(jsonEncode(_header())),
    );
    return utf8.decode(plain);
  } on SecretBoxAuthenticationError {
    throw const FormatException(
      'The password is incorrect or the backup is damaged.',
    );
  }
}
