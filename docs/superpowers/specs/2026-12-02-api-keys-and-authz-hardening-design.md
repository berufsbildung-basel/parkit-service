# API keys with Pundit, and API authz hardening - design

Date: 2026-12-02. Source research: `parkit-api-keys-research-2026-12-02.md` (round 2 is authoritative).

## Intent

Two non-browser consumers need parkit API access:

1. The accounting skill (foa-accounting-skills) disables users after 90 days of dunning. It finds the user by `cashctrl_person_id` and calls `PUT /api/v1/users/:id/disable`.
2. Later: 8 LED displays at the parking spots, each a service user with its own key (PR 3, not in this design's build scope).

Today the API only knows the Devise/Okta session. A key makes every API hole reachable non-interactively, so the existing holes get fixed first, in their own PR.

## Goals

- PR 1: close the four API authorization/transport gaps found in code.
- PR 2: revocable, expiring, admin-managed API keys whose every ability is an explicit Pundit clause. First consumer: the accounting key (read users, disable users).

## Non-goals

- Display endpoint, key-to-parking-spot binding, `rack-attack` rate limiting, ETag caching (PR 3).
- Self-service keys for normal users.
- OAuth, refresh tokens, any gem.
- Web (HTML) controllers accepting keys. Keys work on `/api/v1/*` only.

## Anti-goals

- A key inheriting human rights (no service user with role `admin`).
- A key that can do anything not explicitly granted by a policy clause (fail open).
- Storing the raw token anywhere (DB, logs, flash/session cookie).
- Accepting the token in a query parameter (Heroku router logs paths).

## Constraints

- Rails 7.2.3, Devise 4.9.4, Pundit 2.5.2, Ruby 3.4.13, Postgres, uuid primary keys.
- Single Heroku app `parkit-bsl` = prod. No cache store configured.
- Role enum is positional: `%i[user led_matrix admin facilities]`. Append only.
- `filter_parameter_logging` already covers `:token`, `:_key`.
- Existing policy specs construct policies with a bare `User`; they must keep passing.

## Approaches (PR 2)

1. **Key as part of the Pundit actor (chosen).** `pundit_user` returns `AuthContext(user, api_key)`. Policies grant key abilities in explicit clauses; everything else denies because the service role passes no human check. Only option that satisfies "keys must be in Pundit".
2. Key signs in as its service user, scopes checked in a `before_action`. Simpler, but key rights live outside Pundit and the service user would need `admin`. Rejected (research round 2 withdrew it).
3. Gem (`api_keys`, `devise-api`, `devise_token_auth`, Doorkeeper). None is Pundit-aware; wrong shape or too large. Rejected.

User picked scope A: PR 1 fixes, then PR 2 keys. PR 3 displays later.

## PR 1 - API authz hardening

Branch `fix/api-authz-hardening`. Each fix gets a request or policy spec that fails before the fix.

1. **Self-escalation.** Add `UserPolicy#manage?` = `user.admin?`. `Api::V1::UsersController#change_role`, `#disable`, `#enable` authorize `:manage?`. `update?`/`edit?` unchanged (web edit permits `role`/`disabled` only for admins already; API `update` permits only `preferred_language`). Fix the misleading comment.
2. **JSON 403.** `Api::ApplicationController#user_not_authorized` renders `render_json_error :forbidden, :not_authorized` (new i18n `error_messages.not_authorized`). `render_json_error` moves from `Api::V1::ApiController` up to `Api::ApplicationController` (or the 403 handler is defined in `ApiController`) so the base can use it.
3. **`today` and `check_availability` require login.** Drop the `require_authentication` exception list entirely. Replace `skip_authorization` with `authorize ParkingSpot, :today?` / `:check_availability?`, both `true` for any authenticated user. `check_availability` renders the same partial with vehicles and licence plates, and the `vehicle_id` it needs is exactly what `today` leaked, so it is the same hole. Verified: neither the frontend nor the LED prototype (parkit-led PR 1, uses a mock `/api/v1/panels/42`) calls either endpoint. Existing `check_availability` request specs sign in already or get updated to.
4. **`force_ssl`.** `config.force_ssl = true` in production. Heroku sets `X-Forwarded-Proto`, so redirects and secure cookies work. HSTS default (no subdomains, no preload). No exclusions: there is no health-check route, and Rails redirects non-GET with 307/308, so a mistaken `http://` PUT is not silently turned into a GET. Clients must use `https://`.
5. **Callers of `change_role`/`disable`/`enable`.** Verified: nothing in `app/javascript` or the views calls them; only admins via scripts would. Moving them to `manage?` breaks no legitimate caller.

Tracking: private draft advisory GHSA-5vvm-vw8g-w2fp. The PR gets a neutral title and references it; after deploy the advisory is published and a public issue linked to the PR is opened.

## PR 2 - API keys

Branch `feat/api-keys`.

### Data

Migration `api_keys` (uuid pk):

| column | type | notes |
|---|---|---|
| `user_id` | uuid fk users, not null | the service user (bearer) |
| `name` | string, not null | human label |
| `kind` | string, not null | `service` now; `led` reserved for PR 3 |
| `token_digest` | string, not null, unique index | HMAC-SHA256 hex |
| `token_prefix` | string, not null | first 12 chars of the raw token, for display |
| `scopes` | string array, default `[]`, not null | e.g. `users:read`, `users:disable` |
| `expires_at` | datetime, not null | |
| `revoked_at` | datetime | soft revoke, never delete |
| `last_used_at` | datetime | debounced, at most one write per 5 min |
| `last_used_ip` | inet | written with `last_used_at` |
| `created_by_id` | uuid fk users, not null | admin who created it |

Role enum: append `service` -> `%i[user led_matrix admin facilities service]`. Add it to the role select in `app/views/users/edit.html.erb`.

### Token

- Format `pk_svc_` + 32 random bytes base58 (`SecureRandom.base58(43)`). Prefix per kind (`pk_led_` in PR 3).
- Digest: `OpenSSL::HMAC.hexdigest('SHA256', secret, token)`, secret = `Rails.application.key_generator.generate_key('parkit api key digest', 32)`. No new config var; rotating `secret_key_base` invalidates all keys (and all sessions, already the case).
- Lookup by `token_digest` via unique index (timing-safe enough; no string compare).
- Raw token returned exactly once from `ApiKey.issue!(...)`.

### Model `ApiKey`

- `belongs_to :user`, `belongs_to :created_by, class_name: 'User'`. `User has_many :api_keys`.
- `SCOPES = %w[users:read users:disable]`, validated subset.
- `scope :active` = not revoked, not expired.
- `self.authenticate(raw)` -> active key or nil, nil also when `user.disabled?`.
- `grants?(scope)`, `revoke!`, `touch_usage!(ip)` (debounced).
- `issue!(user:, name:, scopes:, expires_at:, created_by:)` -> `[api_key, raw_token]`.

### Authentication (concern `ApiKeyAuthenticatable` in `Api::ApplicationController`)

- If `Authorization: Bearer ...` is present: `ApiKey.authenticate`. Valid -> `@current_api_key`, `current_user` returns the key's user, no `sign_in`, no session, no trackable write. Invalid/expired/revoked/disabled -> 401 `authentication_required`, even if a session cookie is also present.
- No bearer header -> existing Devise session path unchanged.
- `pundit_user` -> `AuthContext.new(user: current_user, api_key: @current_api_key)`.
- Log `api_key_id` per request via `append_info_to_payload` (lograge-free; shows in the request log line only if configured; otherwise `Rails.logger.info` one line).

### Pundit

- `AuthContext = Data.define(:user, :api_key)`.
- `ApplicationPolicy#initialize(actor, record)`: if `actor` is an `AuthContext`, unpack to `@user`, `@api_key`; a bare `User` sets `@api_key = nil`. Same for `ApplicationPolicy::Scope`. Existing specs keep passing.
- Helpers: `api_key` reader; `key_grants?(scope)` = `api_key.present? && api_key.grants?(scope)`; `owner_of?(user_id)` = `api_key.nil? && user.id == user_id`.
- Replace every own-record comparison (`user.id == record.user_id`, `user.id == record.id`) in Reservation, Vehicle, User policies and their Scopes (`where(user_id: user.id)`) with the key-aware form: own-record access is for sessions only; a key's Scope falls to `none` unless granted.
- `service` role passes no `admin?` / `can_manage_reservations?` check, so all other clauses deny.
- Key clauses:
  - `UserPolicy#show?` += `key_grants?('users:read')`
  - `UserPolicy::Scope#resolve` -> `scope.all` if `key_grants?('users:read')`
  - `UserPolicy#disable?` = `user.admin? || (key_grants?('users:disable') && record.user?)`; `Api::V1::UsersController#disable` authorizes `:disable?` (PR 1 had `:manage?`). A key can only disable plain `user`-role accounts, never admins, facilities or other service users (builder-check call, mine).
  - `enable?`, `change_role?` stay `manage?` (admin only).

### What "disabled" means (unchanged)

`users.disabled` does not end sessions or block login; it blocks new reservations (`AvailabilityCheckRequest`, `ReservationValidator`). That is the dunning intent. For keys, `ApiKey.authenticate` additionally rejects a key whose service user is disabled, which makes `disabled` the per-user kill switch for keys.

### Role audit

`can_manage_reservations?` is `admin? || facilities?`; no other role predicate or `role ==` comparison exists in `app/`. Appending `service` grants nothing. The deny matrix guards future changes.

### API additions

- `GET /api/v1/users?cashctrl_person_id=123` filters the (policy-scoped) index.
- `_user.json.jbuilder` adds `cashctrl_person_id`.

### Admin UI

- `Admin::ApiKeysController` (`index new create destroy`) under `namespace :admin`, plus `ApiKeyPolicy` (admin only; `Admin::BaseController` already lets facilities in, so the policy is the real gate).
- Index: name, prefix, service user, scopes, created by, last used / IP, expires, status (active/expired/revoked).
- New: name, scope checkboxes, expiry (default 90 days, choices 30/90/365).
- Create: creates the service user (`role: service`, `billing_type: exempt`, `username: svc-<slug>`, `email: svc-<slug>@service.parkit.invalid`, no `provider`/`uid` so Okta login cannot match it) and the key in one transaction; renders the raw token once in the response body with a "will not be shown again" notice. Not via flash.
- Destroy: `revoke!`. Revoked keys stay listed.
- Nav link for admins.

### Specs

- Model: issue/authenticate, digest not raw, expiry, revoke, disabled user, debounce.
- Policy: deny matrix - an `AuthContext` with a service key (all scopes) against every action of every policy is false except `UserPolicy#show?`, `#disable?`, Scope `all`. Same matrix with no scopes is all false.
- Request: valid key 200 on `GET /users`, filter by `cashctrl_person_id`, `PUT disable` 200; `enable`/`change_role` 403 JSON; missing scope 403; bad/expired/revoked/disabled-user key 401; bearer wins over session; session-only still works.
- Admin: non-admin (incl. facilities) denied; token shown once, only digest stored.

## Left to the builder

- Exact i18n wording, view markup (follow existing admin views).
- Where `render_json_error` lives (base or V1 controller).
- Request log line format for `api_key_id`.
- Service-user slug collisions: surface the uniqueness error in the form (no auto-suffix). `User` has no create hooks, so creating a service user triggers no CashCtrl or mail side effects.
- `last_used_ip` from `request.remote_ip` (Heroku router sets `X-Forwarded-For`; Rails default trusted proxies suffice).
