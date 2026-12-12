import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoButton, CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terrapin/auth/auth_store.dart';
import 'package:terrapin/auth/supabase_auth.dart';
import 'package:terrapin/config/supabase_config.dart';
import 'package:terrapin/ui/ios_chrome.dart';
import 'package:terrapin/pins/grok_filter.dart';
import 'package:terrapin/pins/grok_question.dart';
import 'package:terrapin/pins/geocoder.dart';
import 'package:terrapin/pins/organizer_screen.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/place_id_lookup.dart';
import 'package:terrapin/pins/share_bridge.dart';
import 'package:terrapin/pins/share_intake.dart';
import 'package:terrapin/pins/supabase_pin_directory.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  final client = Supabase.instance.client;
  final auth = AuthStore(SupabaseAuth(client));
  final shares = ShareIntake();
  runApp(
    TerraPinApp(
      auth: auth,
      pins: SupabasePinDirectory(client),
      shares: shares,
      placeIds: SupabasePlaceIdLookup(client),
      geocoder: SupabaseGeocoder(client),
    ),
  );
  await ShareBridge.bind(shares);
}

class TerraPinApp extends StatelessWidget {
  const TerraPinApp({
    super.key,
    required this.auth,
    required this.pins,
    this.questions,
    this.shares,
    this.placeIds = const SkippingPlaceIdLookup(),
    this.geocoder = const DisabledGeocoder(),
  });

  final AuthStore auth;
  final PinDirectory pins;
  final QuestionInterpreter? questions;
  final ShareIntake? shares;
  final PlaceIdLookup placeIds;
  final Geocoder geocoder;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TerraPin',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F6B4A)),
        useMaterial3: true,
      ),
      builder: (context, child) {
        return Theme(data: withIosChrome(Theme.of(context)), child: child!);
      },
      home: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          if (auth.isLoggedIn) {
            return OrganizerScreen(
              auth: auth,
              directory: pins,
              questions: questions ?? GrokQuestionInterpreter(),
              shares: shares,
              placeIds: placeIds,
              geocoder: geocoder,
            );
          }
          return AuthScreen(auth: auth);
        },
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.auth});

  final AuthStore auth;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _registering = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });

    final result = _registering
        ? await widget.auth.register(_email.text, _password.text)
        : await widget.auth.login(_email.text, _password.text);

    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
      _notice = result.notice;
    });
  }

  String get _authActionLabel {
    if (_busy) return 'Please wait';
    return _registering ? 'Create account' : 'Log in';
  }

  String get _toggleLabel {
    return _registering
        ? 'Already have an account? Log in'
        : 'Need an account? Create one';
  }

  void _toggleMode() {
    setState(() {
      _registering = !_registering;
      _error = null;
      _notice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ios = cupertinoPlatform(context);
    final fieldBorder = ios
        ? OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          )
        : const OutlineInputBorder();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('TerraPin', style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 8),
                    Text(
                      _registering ? 'Create an account' : 'Log in',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      key: const Key('email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Email',
                        filled: ios,
                        fillColor: ios ? const Color(0xFFE5E5EA) : null,
                        border: fieldBorder,
                      ),
                      validator: (value) {
                        final email = value?.trim() ?? '';
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(email)) {
                          return 'Enter a valid email.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const Key('password'),
                      controller: _password,
                      obscureText: _obscure,
                      autofillHints: _registering
                          ? const [AutofillHints.newPassword]
                          : const [AutofillHints.password],
                      textInputAction: _registering
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onFieldSubmitted: (_) {
                        if (!_registering) _submit();
                      },
                      decoration: InputDecoration(
                        labelText: 'Password',
                        filled: ios,
                        fillColor: ios ? const Color(0xFFE5E5EA) : null,
                        border: fieldBorder,
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            ios
                                ? (_obscure
                                      ? CupertinoIcons.eye
                                      : CupertinoIcons.eye_slash)
                                : (_obscure
                                      ? Icons.visibility
                                      : Icons.visibility_off),
                          ),
                        ),
                      ),
                      validator: (value) {
                        if ((value ?? '').isEmpty) return 'Enter a password.';
                        if (_registering && (value ?? '').length < 8) {
                          return 'Use at least 8 characters.';
                        }
                        return null;
                      },
                    ),
                    if (_registering) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('confirm'),
                        controller: _confirm,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Confirm password',
                          filled: ios,
                          fillColor: ios ? const Color(0xFFE5E5EA) : null,
                          border: fieldBorder,
                        ),
                        validator: (value) {
                          if (value != _password.text) {
                            return 'Passwords do not match.';
                          }
                          return null;
                        },
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        key: const Key('auth-error'),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    if (_notice != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _notice!,
                        key: const Key('auth-notice'),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (ios)
                      CupertinoButton.filled(
                        key: const Key('submit'),
                        onPressed: _busy ? null : _submit,
                        child: Text(_authActionLabel),
                      )
                    else
                      FilledButton(
                        key: const Key('submit'),
                        onPressed: _busy ? null : _submit,
                        child: Text(_authActionLabel),
                      ),
                    const SizedBox(height: 8),
                    if (ios)
                      CupertinoButton(
                        key: const Key('toggle-mode'),
                        onPressed: _busy ? null : _toggleMode,
                        child: Text(_toggleLabel),
                      )
                    else
                      TextButton(
                        key: const Key('toggle-mode'),
                        onPressed: _busy ? null : _toggleMode,
                        child: Text(_toggleLabel),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
