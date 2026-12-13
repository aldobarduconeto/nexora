import 'package:flutter/material.dart';
import 'package:nexora/src/utils/app_text.dart';
import 'package:nexora/src/services/local_data_service.dart';
import 'package:nexora/src/views/device_mirror_receive_view.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';
import 'package:nexora/src/views/widgets/crypto_avatar.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({super.key, required this.onSignedIn});
  final VoidCallback onSignedIn;
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _form = GlobalKey<FormState>();
  final _nickname = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nickname.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await LocalDataService.instance.signIn(_nickname.text);
      if (mounted) widget.onSignedIn();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppText.identityFailed.of(context))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openMirror() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DeviceMirrorReceiveView(
          onAccountMirrored: () {
            Navigator.pop(context);
            widget.onSignedIn();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trimmedName = _nickname.text.trim();

    return AmbientBackdrop(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 720;
              final form = _SignInForm(
                formKey: _form,
                nickname: _nickname,
                trimmedName: trimmedName,
                saving: _saving,
                onSignIn: _signIn,
                onOpenMirror: _openMirror,
              );
              final intro = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const StatusPill(label: 'Offline-first', showDot: true),
                  const SizedBox(height: AppSpace.lg),
                  Text(
                    AppText.signInHeading.of(context),
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontSize: wide ? 38 : 30,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    AppText.signInDescription.of(context),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  _Benefit(
                    icon: Icons.shield_outlined,
                    title: AppText.encryption.of(context),
                    subtitle: AppText.encryptionDetails.of(context),
                  ),
                  _Benefit(
                    icon: Icons.videocam_outlined,
                    title: AppText.media.of(context),
                    subtitle: AppText.mediaDetails.of(context),
                  ),
                  _Benefit(
                    icon: Icons.key_rounded,
                    title: AppText.localKey.of(context),
                    subtitle: AppText.localKeyDetails.of(context),
                  ),
                ],
              );

              if (!wide) {
                return ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const BrandMark(size: 36),
                          const SizedBox(width: AppSpace.sm),
                          Text('Nexora', style: theme.textTheme.titleLarge),
                        ],
                      ),
                      const SizedBox(height: AppSpace.xl),
                      intro,
                      const SizedBox(height: AppSpace.lg),
                      form,
                    ],
                  ),
                );
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: FrostedCard(
                  elevated: true,
                  padding: EdgeInsets.zero,
                  borderRadius: AppRadius.xl + 4,
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpace.xxl),
                            child: intro,
                          ),
                        ),
                        Container(width: 1, color: colors.outlineVariant),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpace.xxl),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    const BrandMark(size: 40),
                                    const SizedBox(width: AppSpace.sm),
                                    Text(
                                      'Nexora',
                                      style: theme.textTheme.titleLarge,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpace.xl),
                                form,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SignInForm extends StatelessWidget {
  const _SignInForm({
    required this.formKey,
    required this.nickname,
    required this.trimmedName,
    required this.saving,
    required this.onSignIn,
    required this.onOpenMirror,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController nickname;
  final String trimmedName;
  final bool saving;
  final Future<void> Function() onSignIn;
  final VoidCallback onOpenMirror;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FrostedCard(
            elevated: false,
            backgroundColor: colors.surfaceContainerLow,
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Row(
              children: [
                CryptoAvatar(
                  seedKey: trimmedName.isNotEmpty
                      ? trimmedName
                      : 'default_avatar_seed',
                  title: trimmedName.isNotEmpty ? trimmedName : 'N',
                  size: 48,
                ),
                const SizedBox(width: AppSpace.md + 2),
                Expanded(
                  child: TextFormField(
                    controller: nickname,
                    maxLength: 32,
                    enabled: !saving,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => onSignIn(),
                    decoration: InputDecoration(
                      labelText: AppText.nickname.of(context),
                      hintText: AppText.nicknameHint.of(context),
                      counterText: '',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? AppText.nicknameRequired.of(context)
                        : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: saving ? null : onSignIn,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: saving
                  ? SizedBox.square(
                      key: const ValueKey('progress'),
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onPrimary,
                      ),
                    )
                  : Text(
                      AppText.createIdentity.of(context),
                      key: const ValueKey('label'),
                    ),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: saving ? null : onOpenMirror,
            icon: const Icon(Icons.devices_rounded, size: 18),
            label: Text(AppText.mirrorAccount.of(context)),
          ),
        ],
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpace.xxs),
                Text(subtitle, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
