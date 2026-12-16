# Backend setup

Use an isolated Supabase project with Auth, Storage, and Realtime. Apply the SQL files in `supabase/migrations/` in filename order using your own Supabase tooling. The reference migration contains catalog data used by the app.

## Auth and Storage

Configure email authentication and allow the mobile recovery callback `com.atlantiko.atlantiko://auth-callback/` in Supabase Auth. For a web deployment, configure the deployed web origin as appropriate for the callback. Review the installed RLS policies, RPC grants, Storage rules, and Realtime publication before connecting a client. Supply the project HTTPS URL and publishable key through the example configuration in the repository.

## Native push

Configure Firebase for your Android and iOS application IDs. On Android, create the ignored `android/app/src/main/res/values/firebase_config.xml` file with a `<resources>` element containing four strings from your own Firebase project:

| String resource | Firebase configuration field |
| --- | --- |
| `google_app_id` | Matching Android client's `client_info.mobilesdk_app_id` |
| `google_api_key` | Matching client's `api_key[0].current_key` |
| `gcm_defaultSenderId` | `project_info.project_number` |
| `project_id` | `project_info.project_id` |

On iOS, add your local `GoogleService-Info.plist` to the Runner target, enable Push Notifications and Background Modes → Remote notifications, and configure APNs in Firebase. Keep the private APNs key in your secret store. Enable the Flutter client with `--dart-define=ENABLE_PUSH_NOTIFICATIONS=true` in a live build.

The `push-dispatch` Edge Function reads `SUPABASE_URL`, `PUSH_DATABASE_KEY`, `PUSH_WORKER_SECRET`, `FIREBASE_PROJECT_ID`, and `FCM_SERVICE_ACCOUNT_JSON` from its server environment. Configure your own scheduled caller and use the shared worker secret to authenticate it. Push is optional for local demos.

## SQL policy tests

From the repository root, install `@electric-sql/pglite` into a temporary folder and run the migration harness.

```sh
npm install --prefix tmp/db-check @electric-sql/pglite
node supabase/tests/run_local.mjs
```

The harness uses stub Auth and Storage tables. Live Auth callbacks, signed image downloads, Realtime receipt, and push delivery require separate verification.
