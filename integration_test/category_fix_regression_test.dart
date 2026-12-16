import 'package:integration_test/integration_test.dart';
import '../test/support/category_fix_checks.dart';
import 'category_navigation_test.dart' as category_navigation;
import 'support/live_marketplace_check.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  categoryFixChecks();
  category_navigation.main();
  liveMarketplaceCheck();
}
