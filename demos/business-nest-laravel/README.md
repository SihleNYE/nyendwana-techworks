# The Business Nest — Laravel/MySQL foundation

A Laravel 12 foundation for secure account access and owner-only business profile management. Dependencies, migrations and runtime tests have not yet been run in the development sandbox, so functionality is not yet verified. This is a private foundation, **not** the live Business Nest service. It has no public business listings, posts, uploads, reviews, likes, subscriptions, billing or Paystack integration. Do not deploy it as a public listing service.

The scaffold is based on the official `laravel/laravel` 12.x application skeleton and Laravel Breeze 2.x Blade authentication scaffolding, with the Business Nest navy/gold/stone palette and account screens adapted from the existing prototype.

## Requirements

- PHP 8.2 or newer, with Laravel's standard extensions including `pdo_mysql`, `mbstring`, `openssl`, `tokenizer`, `xml`, `ctype`, `fileinfo` and `bcmath`.
- Composer 2.
- MySQL 8+ or a compatible MariaDB server.
- `pdo_sqlite` is needed only for the default in-memory feature tests.

## Local setup

1. Create a MySQL database and database user for this app. Keep the user limited to this database; do not reuse production credentials.
2. From this directory, install PHP dependencies and prepare the environment:

   ```sh
   composer install
   cp .env.example .env
   php artisan key:generate
   ```

3. Edit `.env` with the local database name, username and password. Configure a real SMTP mail account (or a local mail catcher such as Mailpit) so registration verification and password-reset links can be delivered. Do not commit `.env`, credentials or generated secrets.
4. Run the migrations and start the local server:

   ```sh
   php artisan migrate
   php artisan serve
   ```

5. Visit the local URL printed by Artisan, create an owner account, and verify its email using the delivered link before opening the owner area.

The supplied `.env.example` is for local development and uses a local SMTP mail-catcher address. For any later hosted environment, set a unique `APP_KEY`, `APP_ENV=production`, `APP_DEBUG=false`, a correct HTTPS `APP_URL`, real database/mail credentials, and secure cookie/session settings such as `SESSION_SECURE_COOKIE=true`. Use a trusted SMTP sender and confirm outbound mail, HTTPS, backups, logging and recovery before inviting real owners. This repository does not include deployment configuration.

## Tests

The test environment in `phpunit.xml` uses an in-memory SQLite database and array mail/session/cache drivers, so it does not modify the configured MySQL database:

```sh
php artisan test
```

The suite includes Laravel Breeze authentication feature tests plus owner-profile validation, verified-account gating, privacy and cross-owner authorization checks. Make sure the PHP SQLite extension is enabled before running the suite.

## Security and scope

- Registration, login, logout, password reset, signed email verification, CSRF protection and login throttling use Laravel/Breeze conventions.
- The dashboard and profile endpoints require both an authenticated and email-verified user.
- A database unique constraint allows one profile per owner. `BusinessProfilePolicy` authorizes profile reads/updates, and the controller only creates through the signed-in user's relationship. A guessed profile ID is not sufficient to read or modify another owner's profile.
- The profile stores a business name, short description and owner-entered WhatsApp number. These fields are only rendered inside authenticated, owner-authorized pages. The account email is not collected as a business contact or included in any public page. There is deliberately no public profile route.
- Password-reset requests return the same public status message whether an email is registered, while Laravel sends its short-lived reset notification to a matching account.
- No upload, listing, public discovery, payment, subscription, review or like routes are implemented; the interface says these are not enabled.

## Project layout

- `app/Http/Controllers/Auth/` — Laravel/Breeze session, verification and recovery flows.
- `app/Http/Controllers/BusinessProfileController.php` — validated owner-scoped profile create/edit.
- `app/Policies/BusinessProfilePolicy.php` — owner authorization.
- `database/migrations/` — Laravel account tables and the private business-profile table.
- `resources/views/` — server-rendered auth and owner screens.
- `public/css/business-nest.css` — existing Business Nest palette and responsive styling.

No database, mail credentials, real listing content or deployment changes are included.
