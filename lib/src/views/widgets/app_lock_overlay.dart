import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexora/src/services/app_lock_service.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';

/// Escudo de bloqueio em tela cheia com teclado numérico tátil e suporte a teclado físico.
class AppLockOverlay extends StatefulWidget {
  const AppLockOverlay({super.key});

  @override
  State<AppLockOverlay> createState() => _AppLockOverlayState();
}

class _AppLockOverlayState extends State<AppLockOverlay> {
  final _lock = AppLockService.instance;
  final FocusNode _focusNode = FocusNode();
  String _entered = '';
  bool _verifying = false;
  bool _shakeError = false;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _lock.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _lock.remainingCooldownSeconds > 0) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _lock.removeListener(_refresh);
    _focusNode.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _appendDigit(String digit) async {
    if (_verifying || _lock.remainingCooldownSeconds > 0) return;
    final targetLen = _lock.pinLength;
    if (_entered.length >= targetLen) return;

    HapticFeedback.selectionClick();
    setState(() {
      _shakeError = false;
      _entered += digit;
    });

    if (_entered.length == targetLen) {
      setState(() => _verifying = true);
      final ok = await _lock.verifyAndUnlock(_entered);
      if (!mounted) return;
      if (!ok) {
        HapticFeedback.heavyImpact();
        setState(() {
          _verifying = false;
          _entered = '';
          _shakeError = true;
        });
      } else {
        HapticFeedback.mediumImpact();
        setState(() {
          _verifying = false;
          _entered = '';
        });
      }
    }
  }

  void _backspace() {
    if (_verifying || _entered.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _shakeError = false;
      _entered = _entered.substring(0, _entered.length - 1);
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    final label = event.character;
    if (label != null && RegExp(r'^\d$').hasMatch(label)) {
      unawaited(_appendDigit(label));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final targetLen = _lock.pinLength;
    final cooldown = _lock.remainingCooldownSeconds;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Material(
        color: isDark
            ? const Color(0xFF070A12).withValues(alpha: 0.94)
            : const Color(0xFFF3F6FC).withValues(alpha: 0.95),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: AmbientBackdrop(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 370),
                    child: FrostedCard(
                      elevated: true,
                      borderRadius: 26,
                      padding: const EdgeInsets.fromLTRB(26, 28, 26, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              const BrandMark(size: 52),
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: colors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.surface,
                                    width: 2,
                                  ),
                                ),
                                child: Icon(
                                  Icons.lock_rounded,
                                  size: 11,
                                  color: colors.onPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Cofre Nexora Bloqueado',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            cooldown > 0
                                ? 'Muitas tentativas. Aguarde ${cooldown}s para tentar novamente.'
                                : (_shakeError
                                    ? 'PIN incorreto. Tente novamente.'
                                    : 'Digite seu PIN de $targetLen dígitos para desbloquear'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: _shakeError || cooldown > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: _shakeError || cooldown > 0
                                  ? colors.error
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 22),

                          // Indicadores de dígitos do PIN
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(targetLen, (i) {
                              final filled = i < _entered.length;
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                margin: const EdgeInsets.symmetric(horizontal: 7),
                                width: filled ? 15 : 13,
                                height: filled ? 15 : 13,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: filled
                                      ? (_shakeError ? colors.error : colors.primary)
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: _shakeError
                                        ? colors.error
                                        : (filled
                                            ? colors.primary
                                            : colors.outlineVariant),
                                    width: 1.8,
                                  ),
                                  boxShadow: filled
                                      ? [
                                          BoxShadow(
                                            color: colors.primary.withValues(alpha: 0.45),
                                            blurRadius: 8,
                                          ),
                                        ]
                                      : null,
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 26),

                          // Teclado numérico 3x4
                          for (final row in const [
                            ['1', '2', '3'],
                            ['4', '5', '6'],
                            ['7', '8', '9'],
                          ]) ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                for (final digit in row)
                                  _KeypadButton(
                                    label: digit,
                                    enabled: cooldown == 0 && !_verifying,
                                    onTap: () => _appendDigit(digit),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _KeypadButton(
                                icon: Icons.clear_all_rounded,
                                tooltip: 'Limpar',
                                enabled: _entered.isNotEmpty && !_verifying,
                                subtle: true,
                                onTap: () => setState(() => _entered = ''),
                              ),
                              _KeypadButton(
                                label: '0',
                                enabled: cooldown == 0 && !_verifying,
                                onTap: () => _appendDigit('0'),
                              ),
                              _KeypadButton(
                                icon: Icons.backspace_outlined,
                                tooltip: 'Apagar dígito',
                                enabled: _entered.isNotEmpty && !_verifying,
                                subtle: true,
                                onTap: _backspace,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.verified_user_outlined,
                                size: 13,
                                color: colors.primary.withValues(alpha: 0.8),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'PBKDF2-SHA256 • Proteção Local Criptografada',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurfaceVariant.withValues(alpha: 0.75),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    this.label,
    this.icon,
    this.tooltip,
    required this.enabled,
    required this.onTap,
    this.subtle = false,
  });

  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool enabled;
  final VoidCallback onTap;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final button = Material(
      color: subtle
          ? Colors.transparent
          : (isDark
              ? colors.surfaceContainerHighest.withValues(alpha: 0.45)
              : colors.surfaceContainerHighest.withValues(alpha: 0.55)),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: subtle
                ? null
                : Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.45),
                  ),
          ),
          alignment: Alignment.center,
          child: label != null
              ? Text(
                  label!,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: enabled
                        ? colors.onSurface
                        : colors.onSurfaceVariant.withValues(alpha: 0.35),
                  ),
                )
              : Icon(
                  icon,
                  size: 21,
                  color: enabled
                      ? colors.onSurfaceVariant
                      : colors.onSurfaceVariant.withValues(alpha: 0.28),
                ),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Diálogo para configurar o PIN principal ou o PIN de Camuflagem Anti-Coação.
Future<bool> showPinSetupDialog(
  BuildContext context, {
  bool isDecoy = false,
}) async {
  final lock = AppLockService.instance;
  final pinCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  final formKey = GlobalKey<FormState>();
  String? errorText;
  bool saving = false;

  final result = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (context, setDialogState) {
        final colors = Theme.of(context).colorScheme;
        final requiredLen = isDecoy ? lock.pinLength : null;

        return AlertDialog(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (isDecoy ? Colors.amber : colors.primary)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isDecoy ? Icons.masks_rounded : Icons.lock_outline_rounded,
                  color: isDecoy ? Colors.amber : colors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isDecoy
                      ? 'Configurar PIN de Camuflagem'
                      : 'Configurar PIN de Bloqueio',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isDecoy
                          ? 'Ao digitar este PIN alternativo na tela de bloqueio, o Nexora abrirá em Modo Camuflado ocultando todas as suas conversas e comunidades reais até que você bloqueie novamente e use o PIN principal.'
                          : 'Escolha um PIN numérico de 4 a 6 dígitos. O código é protegido localmente com derivação PBKDF2-HMAC-SHA256.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: pinCtrl,
                      autofocus: true,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: requiredLen ?? 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: isDecoy
                            ? 'PIN de camuflagem ($requiredLen dígitos)'
                            : 'Novo PIN (4 a 6 dígitos)',
                        prefixIcon: const Icon(Icons.pin_outlined),
                        counterText: '',
                      ),
                      validator: (v) {
                        final val = (v ?? '').trim();
                        if (requiredLen != null) {
                          if (val.length != requiredLen) {
                            return 'Informe exatamente $requiredLen dígitos.';
                          }
                        } else if (val.length < 4 || val.length > 6) {
                          return 'Use entre 4 e 6 dígitos numéricos.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: confirmCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: requiredLen ?? 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Confirmar PIN',
                        prefixIcon: Icon(Icons.check_circle_outline_rounded),
                        counterText: '',
                      ),
                      validator: (v) {
                        if ((v ?? '').trim() != pinCtrl.text.trim()) {
                          return 'Os códigos PIN não coincidem.';
                        }
                        return null;
                      },
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorText!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        saving = true;
                        errorText = null;
                      });
                      try {
                        if (isDecoy) {
                          await lock.setupDecoyPin(pinCtrl.text.trim());
                        } else {
                          await lock.setupPrimaryPin(pinCtrl.text.trim());
                        }
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx, true);
                      } on Object catch (e) {
                        setDialogState(() {
                          saving = false;
                          errorText = e.toString().replaceFirst('Invalid argument(s): ', '');
                        });
                      }
                    },
              icon: const Icon(Icons.shield_rounded, size: 17),
              label: const Text('Ativar Proteção'),
            ),
          ],
        );
      },
    ),
  );

  pinCtrl.dispose();
  confirmCtrl.dispose();
  return result == true;
}
