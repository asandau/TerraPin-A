import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terrapin/auth/auth_messages.dart';
import 'package:terrapin/auth/workspace_label.dart';

void main() {
  test('maps auth errors to form copy', () {
    expect(
      messageForAuthException(
        const AuthException('taken', code: 'user_already_exists'),
      ),
      'An account with that email already exists.',
    );
    expect(
      messageForAuthException(
        const AuthException('nope', code: 'invalid_credentials'),
      ),
      'Email or password is wrong.',
    );
    expect(
      messageForAuthException(
        const AuthException('confirm', code: 'email_not_confirmed'),
      ),
      'Confirm your email, then log in.',
    );
    expect(
      messageForAuthException(AuthRetryableFetchException(message: 'offline')),
      'Could not reach TerraPin. Check your connection.',
    );
    expect(
      messageForAuthException(
        const AuthException('bad email', code: 'email_address_invalid'),
      ),
      'That email address is not accepted.',
    );
    expect(
      messageForAuthException(
        const AuthException('limit', code: 'over_email_send_rate_limit'),
      ),
      'The confirmation email limit was reached. Wait about an hour and try again.',
    );
  });

  test('personal workspace wins over a team workspace', () {
    final label = workspaceLabelFromMemberships([
      {
        'tenants': {'name': 'Field notes', 'type': 'team'},
      },
      {
        'tenants': [
          {'name': 'ada@example.com', 'type': 'personal'},
        ],
      },
    ]);

    expect(label, 'Personal workspace');
  });

  test('team workspace uses its name', () {
    final label = workspaceLabelFromMemberships([
      {
        'tenants': {'name': 'Field notes', 'type': 'team'},
      },
    ]);

    expect(label, 'Field notes');
  });
}
