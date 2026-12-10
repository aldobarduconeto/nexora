import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nexora/src/services/conversation_tabs_service.dart';

/// Serviço de proteção local por PIN criptográfico (PBKDF2-HMAC-SHA256)
/// com suporte a PIN de Camuflagem Anti-Coação (Decoy Mode).
class AppLockService extends ChangeNotifier {
  AppLockService({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static final AppLockService instance = AppLockService();
  static const _storageKey = 'nexora.applock.v1';

  final FlutterSecureStorage _storage;
  static final Pbkdf2 _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 60000,
    bits: 256,
  );

  String? _primaryHash;
  String? _primarySalt;
  String? _decoyHash;
  String? _decoySalt;
  int _pinLength = 4;

  bool _isLocked = false;
  bool _isDecoyActive = false;
  int _failedAttempts = 0;
  DateTime? _cooldownUntil;

  bool get hasPin => _primaryHash != null && _primarySalt != null;
  bool get hasDecoyPin => _decoyHash != null && _decoySalt != null;
  int get pinLength => _pinLength;
  bool get isLocked => _isLocked && hasPin;
  bool get isDecoyActive => _isDecoyActive;
  int get failedAttempts => _failedAttempts;

  int get remainingCooldownSeconds {
    final until = _cooldownUntil;
    if (until == null) return 0;
    final diff = until.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  Future<void> initialize({required bool lockOnStartup}) async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null) {
        _clearInMemory();
        return;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _primaryHash = map['ph'] as String?;
      _primarySalt = map['ps'] as String?;
      _decoyHash = map['dh'] as String?;
      _decoySalt = map['ds'] as String?;
      final len = map['len'] as int? ?? 4;
      _pinLength = (len >= 4 && len <= 6) ? len : 4;
      _isLocked = hasPin && lockOnStartup;
      _isDecoyActive = false;
      notifyListeners();
    } catch (_) {
      _clearInMemory();
    }
  }

  void _clearInMemory() {
    _primaryHash = null;
    _primarySalt = null;
    _decoyHash = null;
    _decoySalt = null;
    _pinLength = 4;
    _isLocked = false;
    _isDecoyActive = false;
    _failedAttempts = 0;
    _cooldownUntil = null;
  }

  static String _generateSalt() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return base64Encode(bytes);
  }

  static Future<String> _deriveHash(String pin, String saltBase64) async {
    final salt = base64Decode(saltBase64);
    final key = await _pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    return base64Encode(await key.extractBytes());
  }

  static bool _constantTimeEquals(String a, String b) {
    final bytesA = utf8.encode(a);
    final bytesB = utf8.encode(b);
    if (bytesA.length != bytesB.length) return false;
    var diff = 0;
    for (var i = 0; i < bytesA.length; i++) {
      diff |= bytesA[i] ^ bytesB[i];
    }
    return diff == 0;
  }

  static bool isValidPinFormat(String pin) =>
      RegExp(r'^\d{4,6}$').hasMatch(pin.trim());

  Future<void> setupPrimaryPin(String pin) async {
    final normalized = pin.trim();
    if (!isValidPinFormat(normalized)) {
      throw ArgumentError('O PIN deve conter de 4 a 6 dígitos numéricos.');
    }
    if (hasDecoyPin && _decoySalt != null && _decoyHash != null) {
      final candidateDecoy = await _deriveHash(normalized, _decoySalt!);
      if (_constantTimeEquals(candidateDecoy, _decoyHash!)) {
        throw ArgumentError('O PIN principal não pode ser igual ao PIN de camuflagem.');
      }
    }
    final salt = _generateSalt();
    final hash = await _deriveHash(normalized, salt);
    _primarySalt = salt;
    _primaryHash = hash;
    _pinLength = normalized.length;
    if (hasDecoyPin && normalized.length != _pinLength) {
      _decoyHash = null;
      _decoySalt = null;
    }
    _isLocked = false;
    _isDecoyActive = false;
    _failedAttempts = 0;
    _cooldownUntil = null;
    await _persist();
    notifyListeners();
  }

  Future<void> setupDecoyPin(String pin) async {
    final normalized = pin.trim();
    if (!hasPin) {
      throw StateError('Configure primeiro o PIN principal.');
    }
    if (!RegExp('^\\d{$_pinLength}\$').hasMatch(normalized)) {
      throw ArgumentError(
        'O PIN de camuflagem deve ter $_pinLength dígitos (mesmo tamanho do PIN principal).',
      );
    }
    final candidatePrimary = await _deriveHash(normalized, _primarySalt!);
    if (_constantTimeEquals(candidatePrimary, _primaryHash!)) {
      throw ArgumentError(
        'O PIN de camuflagem deve ser diferente do PIN principal.',
      );
    }
    final salt = _generateSalt();
    final hash = await _deriveHash(normalized, salt);
    _decoySalt = salt;
    _decoyHash = hash;
    await _persist();
    notifyListeners();
  }

  Future<void> removeDecoyPin() async {
    _decoyHash = null;
    _decoySalt = null;
    _isDecoyActive = false;
    await _persist();
    notifyListeners();
  }

  Future<void> disablePin() async {
    _clearInMemory();
    await _storage.delete(key: _storageKey);
    notifyListeners();
  }

  void lockNow() {
    if (!hasPin) return;
    _isLocked = true;
    notifyListeners();
  }

  Future<bool> verifyAndUnlock(String pin) async {
    if (!hasPin) {
      _isLocked = false;
      notifyListeners();
      return true;
    }
    if (remainingCooldownSeconds > 0) {
      return false;
    }

    final normalized = pin.trim();
    final candidatePrimary = await _deriveHash(normalized, _primarySalt!);
    if (_constantTimeEquals(candidatePrimary, _primaryHash!)) {
      final wasDecoy = _isDecoyActive;
      _isLocked = false;
      _isDecoyActive = false;
      _failedAttempts = 0;
      _cooldownUntil = null;
      if (wasDecoy) {
        ConversationTabsService.instance.closeAllConversationTabs();
      }
      notifyListeners();
      return true;
    }

    if (hasDecoyPin && _decoySalt != null && _decoyHash != null) {
      final candidateDecoy = await _deriveHash(normalized, _decoySalt!);
      if (_constantTimeEquals(candidateDecoy, _decoyHash!)) {
        _isLocked = false;
        _isDecoyActive = true;
        _failedAttempts = 0;
        _cooldownUntil = null;
        ConversationTabsService.instance.closeAllConversationTabs();
        notifyListeners();
        return true;
      }
    }

    _failedAttempts++;
    if (_failedAttempts >= 5) {
      _cooldownUntil = DateTime.now().add(const Duration(seconds: 15));
    }
    notifyListeners();
    return false;
  }

  Future<void> _persist() async {
    if (!hasPin) {
      await _storage.delete(key: _storageKey);
      return;
    }
    await _storage.write(
      key: _storageKey,
      value: jsonEncode({
        'v': 1,
        'ph': _primaryHash,
        'ps': _primarySalt,
        if (_decoyHash != null) 'dh': _decoyHash,
        if (_decoySalt != null) 'ds': _decoySalt,
        'len': _pinLength,
      }),
    );
  }
}
