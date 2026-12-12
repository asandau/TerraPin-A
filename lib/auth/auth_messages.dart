import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns a GoTrue error into a sentence the form can show.
String messageForAuthException(AuthException error) {
  switch (error.code) {
    case 'email_exists':
    case 'user_already_exists':
      return 'An account with that email already exists.';
    case 'invalid_credentials':
    case 'user_not_found':
      return 'Email or password is wrong.';
    case 'email_not_confirmed':
      return 'Confirm your email, then log in.';
    case 'weak_password':
      return 'Use at least 8 characters.';
    case 'over_request_rate_limit':
      return 'Too many attempts. Wait a minute and try again.';
    case 'over_email_send_rate_limit':
      return 'The confirmation email limit was reached. Wait about an hour and try again.';
    case 'signup_disabled':
      return 'New accounts are turned off right now.';
    case 'email_address_invalid':
      return 'That email address is not accepted.';
    default:
      if (error is AuthRetryableFetchException) {
        return 'Could not reach TerraPin. Check your connection.';
      }
      return 'Something went wrong. Try again.';
  }
}
