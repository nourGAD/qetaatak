# How to work on Qetaatak (for any AI or developer)

Read this before changing anything. It is how the app has been built and shipped so far.

## Rules
- **One branch: `main`.** Work and push on `main` only. Do not create new branches (no `upgrade/...`, no feature branches) unless the owner asks.
- **Commits under the owner's name only:** `git -c user.name="Nour Gad" -c user.email="nour0gad@gmail.com" commit ...`
  No co-author lines, no AI attribution in commits or PRs.
- **Never put secrets in the code or ask for them in chat.** The app uses only the public key (`sb_publishable_...`).
  The secret key (`sb_secret_...`), SERPER_API_KEY, GEMINI_API_KEY, GOOGLE_CLIENT_SECRET, signing keys live in GitHub → Settings → Secrets. The owner adds them himself.
- Keep Arabic texts in Egyptian Arabic. Every new text goes in `lib/l10n/strings.dart` (Arabic + English), added just before the `// Time` line, and keys must be unique.

## What runs on push to `main` (GitHub Actions)
| Workflow | When | What it does |
|---|---|---|
| `build-apk.yml` | every push | Builds the signed **APK + AAB** and publishes them on **Releases** as `build-<number>` (`qetaatak-<n>.aab` is the one for Google Play). |
| `v2-validation.yml` ("App checks") | every push | `flutter analyze` + `flutter test`. Must be green. |
| `deploy-web.yml` | push touching the app | Builds and deploys the website https://qatatak.web.app (+ ad preview pages). |
| `deploy-functions.yml` | push touching `supabase/functions` | Deploys the Supabase edge functions. |
| `db-migrate.yml` | push changing `.github/migrate.list` | Runs the SQL files listed in `.github/migrate.list` on the database. |
| `share-pages.yml` | every 3 hours | Refreshes the per-ad link preview pages. |
| `site-check.yml` | manual | Checks the live site (headers, pages, previews) and saves phone screenshots on branch `site-shots`. |

There is no local Flutter/Android setup: **GitHub builds everything**. Do not ask the owner to build on his PC.

## Database changes
1. Add a new numbered file `supabase/0NN_short_name.sql` (next number after the last one). Make it safe to run twice (`create or replace`, `if not exists`, `on conflict do nothing`).
2. Put **only that file name** in `.github/migrate.list` (replace the old line).
3. Push → `db-migrate` runs it. Open the run log and confirm `HTTP 201` for the file.
- Keep RLS on. Tables are deny-by-default: grant only what the app needs. Admin checks use `private.is_admin()` (reads the `public.admins` table).

## Edge functions
- Code in `supabase/functions/<name>/index.ts`. Check before pushing: `npx -y deno@2 check supabase/functions/<name>/index.ts`
- Store search (`global-search`): outside searches cost money (Serper). Searches go live **only when the user taps** (`live: true`); saved results show otherwise. Each section has its own shops in the `SPECIAL` table — keep sections returning only their own kind of items.

## Releasing an update (how to "build")
1. Push the change to `main`.
2. Wait until **Build APK** and **App checks** are green (Actions tab). If a build fails, read the log, fix, push again. Never hand over a failed build.
3. Take the newest release: https://github.com/nourGAD/qetaatak/releases → `build-<n>` → `qetaatak-<n>.aab`.
4. Tell the owner the build number and what changed, in short Egyptian Arabic. He uploads the AAB to Google Play (release notes format: `<ar-EG>…</ar-EG><en-US>…</en-US>`).
5. If the change needs everyone to update, he raises "minimum build" in the app's admin panel → التحديثات.

## Releases page
`build-apk.yml` already keeps only the **newest 10** `build-*` releases (older ones are removed by the workflow after each build). Don't change release clean-up yourself; ask the owner first.
Don't leave extra builds running: if several Build APK runs are queued for old commits, cancel the old ones and keep the newest.

## Check it works before saying "done"
- App checks green + Build APK green + (if web changed) Deploy web green.
- For store search changes: run `warm-cars.yml` (inputs `names` = section names, or `lessons` = a subject) and read the results in the log.
- For website/UI: run `site-check.yml`, then look at the screenshots on branch `site-shots`.
- For database: read the `db-migrate` log.
