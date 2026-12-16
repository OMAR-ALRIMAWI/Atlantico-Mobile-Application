import 'package:integration_test/integration_test.dart';
import '../test/support/authentication_checks.dart';
import 'support/live_authentication_check.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  authenticationChecks(
    includeLayoutMatrix: const bool.fromEnvironment('AUTH_LAYOUT_AUDIT'),
  );
  liveAuthenticationCheck();
}
