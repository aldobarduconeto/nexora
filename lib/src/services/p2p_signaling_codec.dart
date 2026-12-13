import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:nexora/src/services/identity_protocol.dart';

typedef DecodedSignalingDescription = ({
  RTCSessionDescription description,
  SimplePublicKey publicKey,
  String session,
  bool supportsSharedHistory,
});

abstract final class P2PSignalingCodec {
  static Future<DecodedSignalingDescription> decode({
    required String signalingData,
    required String expectedType,
    required String localUserId,
    required String remotePublicKey,
    required String? sessionId,
    required String? offerDigest,
  }) async {
    final decoded = await IdentityProtocol.verify(
      signalingData,
      remotePublicKey,
    );
    final expires = DateTime.parse(decoded['expires'] as String);
    final session = decoded['session'] as String;
    if (decoded['v'] != 2 ||
        decoded['type'] != expectedType ||
        decoded['recipient'] != localUserId ||
        session.length != 36 ||
        expires.isBefore(DateTime.now()) ||
        expires.isAfter(DateTime.now().add(const Duration(minutes: 11))) ||
        decoded['sdp'] is! String ||
        (decoded['sdp'] as String).isEmpty) {
      throw const FormatException(
        'Convite inválido, expirado ou destinado a outra pessoa.',
      );
    }
    if (expectedType == 'answer' &&
        (session != sessionId || decoded['offerDigest'] != offerDigest)) {
      throw const FormatException('A resposta não pertence a este convite.');
    }
    final keyBytes = base64Decode(decoded['publicKey'] as String);
    if (keyBytes.length != 32 || keyBytes.every((byte) => byte == 0)) {
      throw const FormatException('Chave de sessão inválida.');
    }
    return (
      description: RTCSessionDescription(
        decoded['sdp'] as String,
        expectedType,
      ),
      publicKey: SimplePublicKey(keyBytes, type: KeyPairType.x25519),
      session: session,
      supportsSharedHistory: decoded['sharedHistory'] == 1,
    );
  }

  static Future<String> encode({
    required RTCSessionDescription description,
    required SimpleKeyPair ephemeralKeyPair,
    required SimpleKeyPair identityKeyPair,
    required String localUserId,
    required String remotePublicKey,
    required String sessionId,
    required String? offerDigest,
    required String Function(String sdp) transformSdp,
  }) async {
    final key = await ephemeralKeyPair.extractPublicKey();
    return IdentityProtocol.sign({
      'v': 2,
      'sharedHistory': 1,
      'type': description.type,
      'sdp': transformSdp(description.sdp!),
      'publicKey': base64Encode(key.bytes),
      'identity': localUserId,
      'recipient': remotePublicKey,
      'session': sessionId,
      'expires': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 10))
          .toIso8601String(),
      if (description.type == 'answer') 'offerDigest': offerDigest,
    }, identityKeyPair);
  }
}
