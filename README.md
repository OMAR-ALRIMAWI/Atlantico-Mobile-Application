# Atlantiko Mobile Application

[![Flutter CI](https://github.com/OMAR-ALRIMAWI/Atlantico-Mobile-Application/actions/workflows/flutter-ci.yml/badge.svg)](https://github.com/OMAR-ALRIMAWI/Atlantico-Mobile-Application/actions/workflows/flutter-ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.47.9-02569B)
![Dart](https://img.shields.io/badge/Dart-3.13.7-0175C2)
![Riverpod](https://img.shields.io/badge/Riverpod-state_management-0553B1)
![Supabase](https://img.shields.io/badge/Supabase-backend-3FCF8E)

## Project overview

Atlantiko is a mobile marketplace built with Flutter for finding local goods and services, managing listings, and contacting sellers. This public portfolio release includes the application, Supabase migrations, and automated tests. Explore the interface with synthetic demo data or connect a Supabase project you control.

## Project status

These results were recorded while preparing this public release. Current CI results are available through the badge above.

| Verification | Recorded result |
| --- | --- |
| Flutter tests | 217 passed |
| Opt-in screenshot export test | 1 skipped |
| Supabase migrations | 10 applied in the local SQL harness |
| Local authorization and schema assertions | 343 passed |
| Android debug APK | Built successfully with demo configuration |
| Android emulator launch | Not fully verified, emulator boot timed out |
| Hosted authentication workflows | Not fully verified |
| Push notification delivery | Not fully verified |
| iOS build and execution | Not fully verified |

## About Atlantiko

Atlantiko brings products and service listings into a shared catalog. The same account can browse as a buyer and manage its own listings as a seller. The app includes English and Arabic localization and light and dark themes.

## Project objectives

- Make local listings discoverable by category and neighborhood.
- Give sellers a guided workflow for creating and maintaining listings with photos.
- Keep profiles, listing ownership, and conversations scoped to the appropriate users.

## Key features

| Buyer experience | Seller experience |
| --- | --- |
| Browse categories, search and filter results, and open listing details. | Create listings through a guided form with category, details, photos, and preview. |
| Save favorites and view public seller profiles. | Review and manage owned listings, including edits and status changes. |
| Open conversations from listings and use account settings. | Update profile information and respond to buyer conversations. |

## Authentication architecture

The live client uses Supabase Auth for email registration, sign-in, sign-out, session restoration, and password recovery. Recovery uses PKCE and a platform callback. Riverpod exposes session state to account-aware routes and repositories. An explicit demo mode uses local mock repositories and synthetic data so the UI can be explored without a backend.

## Messaging system

The live chat adapter uses Supabase RPCs and Realtime to load conversations and messages and track read state. Database permissions restrict conversation access to participants. The demo uses local chat data. Native push delivery requires a separately configured Firebase project, platform credentials, and a server-side dispatcher.

## Technology stack

- Flutter and Dart for the UI and native app entry points.
- Riverpod for provider state and repository wiring, and GoRouter for navigation.
- Supabase Auth, Postgres, Storage, Realtime, and Edge Functions for the live backend.
- Firebase Cloud Messaging for optional native push delivery.

## Flutter architecture

`lib/main.dart` selects demo or live dependencies. The router lives under `lib/app/`. Feature folders hold screens, providers, view models, and repository implementations. Shared configuration, localization, theme, and preferences are under `lib/core/`.

```mermaid
flowchart TD
    UI[Flutter screens and GoRouter] --> State[Riverpod providers and view models]
    State --> Repositories[Feature repositories]
    Repositories --> Demo[Local demo data]
    Repositories --> Live[Supabase adapters]
    Live --> Backend[Auth, Postgres, Storage and Realtime]
```

Supabase adapters handle backend access behind feature repository interfaces. Database policies and RPC permissions enforce account ownership and conversation membership.

## Supabase integration

Apply the checked-in migrations in order to a Supabase project you control. They define marketplace data, listing images, owner and messaging RPCs, reference data, authorization policies, and push registration tables. See the [backend setup guide](docs/backend.md) for authentication redirects and push configuration.

## Project structure

| Path | Contents |
| --- | --- |
| `lib/` | Flutter app and feature modules |
| `android/`, `ios/`, `web/` | Platform entry points and resources |
| `assets/` | Branding and sample listing images |
| `supabase/` | SQL migrations, policy tests, and push dispatcher |
| `test/`, `integration_test/` | Flutter tests and device scenarios |
| `config/`, `docs/` | Configuration example, setup notes, and screenshots |

## Screenshots

Existing application captures show synthetic demo content. Their appearance may differ from the current build.

<p align="center"><a href="docs/screenshots/login.png"><img src="docs/screenshots/login.png" width="220" alt="Atlantiko Sign-in"></a><br><em>Atlantiko · Sign-in</em></p>

<p align="center"><a href="docs/screenshots/marketplace.png"><img src="docs/screenshots/marketplace.png" width="220" alt="Atlantiko Marketplace"></a><br><em>Atlantiko · Marketplace</em></p>

<p align="center"><a href="docs/screenshots/category-listings.png"><img src="docs/screenshots/category-listings.png" width="220" alt="Atlantiko Category results"></a><br><em>Atlantiko · Category results</em></p>

<p align="center"><a href="docs/screenshots/my-listings.png"><img src="docs/screenshots/my-listings.png" width="220" alt="Atlantiko My Listings"></a><br><em>Atlantiko · My Listings</em></p>

<p align="center"><a href="docs/screenshots/create-listing.png"><img src="docs/screenshots/create-listing.png" width="220" alt="Atlantiko Create listing photos"></a><br><em>Atlantiko · Create listing photos</em></p>

<p align="center"><a href="docs/screenshots/account.png"><img src="docs/screenshots/account.png" width="220" alt="Atlantiko Account"></a><br><em>Atlantiko · Account</em></p>

<p align="center"><a href="docs/screenshots/listing-preview.png"><img src="docs/screenshots/listing-preview.png" width="220" alt="Atlantiko Listing preview"></a><br><em>Atlantiko · Listing preview</em></p>

<p align="center"><a href="docs/screenshots/messaging.png"><img src="docs/screenshots/messaging.png" width="220" alt="Atlantiko Demo conversation"></a><br><em>Atlantiko · Demo conversation</em></p>

## Installation

Use Flutter 3.47.9 stable with its bundled Dart 3.13.7 SDK to match the verified release and CI. The package declares Dart 3.10 or newer. Set up Android Studio or, for iOS, Xcode on macOS, then use `flutter doctor` to check the platform toolchain.

```sh
git clone https://github.com/OMAR-ALRIMAWI/Atlantico-Mobile-Application.git
cd Atlantico-Mobile-Application
```

```sh
flutter pub get
```

## Configuration

For live mode, copy [the example](config/supabase.example.json) to `config/supabase.local.json` and set the HTTPS project URL and its client publishable key. Use a dedicated backend for evaluation. `APP_ENV` accepts `development`, `staging`, or `production`. The build must select its project explicitly.

## Run the application

```sh
# Explore the app using synthetic data.
flutter run --dart-define=DEMO_MODE=true

# Connect to a Supabase project you configured.
flutter run --dart-define-from-file=config/supabase.local.json

# Build an Android debug APK using synthetic data.
flutter build apk --debug --dart-define=DEMO_MODE=true
```

## Testing

```sh
dart format --output=none --set-exit-if-changed lib test integration_test test_driver
flutter analyze
flutter test
```

The Flutter CI workflow runs dependency resolution, formatting, analysis, and unit/widget tests on pushes to main and pull requests targeting main. It uses read-only repository permissions. These tests use local fixtures and require no hosted credentials.

Device integration tests live under `integration_test/`. Select a specific test and device. Scenarios that exercise a live backend require an isolated test project and explicitly supplied configuration. The [backend guide](docs/backend.md) also describes the local SQL policy checks.

## Security considerations

Supply only the project URL and client publishable key through the ignored local configuration file. An unconfigured live build fails validation. Demo mode requires no backend credentials.

Keep privileged credentials in server-side secret storage. Flutter build defines are client-visible. Row-level security policies and RPC grants enforce permissions for database and Storage access. Keep signing material, local configuration, and test account details out of version control.

## Future improvements

- Expand two-account device tests for listing visibility and message delivery.
- Verify password recovery and push delivery across supported mobile platforms.
- Extend automated coverage for accessibility and interrupted uploads.

## Licensing

No reuse license has currently been provided. Contact the repository owner to request permission to reuse the project. Bundled sample image sources are documented in [asset sources](docs/asset-sources.md).
