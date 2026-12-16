# Atlantico Mobile Application

![Flutter](https://img.shields.io/badge/Flutter-mobile-02569B)
![Dart](https://img.shields.io/badge/Dart-language-0175C2)
![Supabase](https://img.shields.io/badge/Supabase-backend-3FCF8E)

## Project overview

Atlantico is a Flutter marketplace for browsing local goods and services, publishing listings, and contacting sellers. This portfolio snapshot includes the mobile application and the Supabase schema that supports its live workflows.

## About Atlantico

Atlantico brings products and service listings into a shared catalog. The same account can browse as a buyer and manage its own listings as a seller. The app includes English and Arabic localization and light and dark themes.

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

These are existing captures of the application with demo content. They may differ from the current appearance.

| Sign-in | Marketplace | Category results |
| --- | --- | --- |
| ![Sign-in screen](docs/screenshots/login.png) | ![Marketplace home](docs/screenshots/marketplace.png) | ![Category results](docs/screenshots/category-listings.png) |

| My Listings | Listing photo step | Account |
| --- | --- | --- |
| ![My Listings screen](docs/screenshots/my-listings.png) | ![Listing photo step](docs/screenshots/create-listing.png) | ![Demo account screen](docs/screenshots/account.png) |

| Listing preview | Demo conversation |
| --- | --- |
| ![Listing preview](docs/screenshots/listing-preview.png) | ![Demo conversation](docs/screenshots/messaging.png) |

## Installation

Install Flutter with Dart 3.10 or newer and set up Android Studio or, for iOS, Xcode on macOS. Use `flutter doctor` to check the platform toolchain.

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

Device integration tests live under `integration_test/`. Select a specific test and device. Scenarios that exercise a live backend require an isolated test project and explicitly supplied configuration. The [backend guide](docs/backend.md) also describes the local SQL policy checks.

## Security considerations

Keep privileged credentials in server-side secret storage. Flutter build defines are client-visible. Row-level security policies and RPC grants enforce permissions for database and Storage access. Keep signing material, local configuration, and test account details out of version control.

## Future improvements

- Expand two-account device tests for listing visibility and message delivery.
- Verify password recovery and push delivery across supported mobile platforms.
- Extend automated coverage for accessibility and interrupted uploads.
