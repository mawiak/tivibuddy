import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

final _random = Random.secure();

/// Random URL-safe text with [bytes] bytes of entropy.
String randomToken([int bytes = 32]) => base64Url
    .encode(List.generate(bytes, (_) => _random.nextInt(256)))
    .replaceAll('=', '');

/// Invite code like `K7QD-M2XP-9HRA`: easy to read aloud and to type with
/// a remote (no 0/O or 1/I).
String randomInviteCode() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final chars = List.generate(
    12,
    (_) => alphabet[_random.nextInt(alphabet.length)],
  ).join();
  return '${chars.substring(0, 4)}-${chars.substring(4, 8)}-'
      '${chars.substring(8)}';
}

/// Invite code as typed by a person, in the stored form.
String normalizeInviteCode(String code) =>
    code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

/// Hash under which tokens and invite codes are stored. They have full
/// entropy, so a plain SHA-256 is enough.
List<int> tokenHash(String token) => sha256.convert(utf8.encode(token)).bytes;

/// Compares without leaking where the first difference is.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

/// Decodes base64 of exactly [length] bytes, or null.
List<int>? decodeKey(String text, int length) {
  try {
    final bytes = base64Decode(text);
    return bytes.length == length ? bytes : null;
  } on FormatException {
    return null;
  }
}
