import 'package:integration_test/integration_test.dart';
import '../test/support/remaining_frontend_checks.dart';
import '../test/support/frontend_checks.dart';
import 'support/live_neighborhood_check.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  localStateChecks();
  neighborhoodChecks();
  frontendFindingsChecks();
  liveNeighborhoodCheck();
  if (const bool.fromEnvironment('FRONTEND_LAYOUT_AUDIT')) {
    frontendLayoutChecks();
    largeTextChecks();
  }
}
