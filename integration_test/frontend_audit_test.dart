import 'package:integration_test/integration_test.dart';
import '../test/support/frontend_checks.dart';
import '../test/supabase_auth_repository_test.dart' as auth_sdk_tests;
import 'support/live_marketplace_check.dart';
import 'category_navigation_test.dart' as category_navigation;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  auth_sdk_tests.main();
  category_navigation.main();
  frontendBehaviorChecks();
  frontendFindingsChecks();
  liveMarketplaceCheck();
}
