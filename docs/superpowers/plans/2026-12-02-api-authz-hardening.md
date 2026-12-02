# API Authz Hardening Implementation Plan (PR 1)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the API holes in GHSA-5vvm-vw8g-w2fp: self-escalation via `change_role`/`disable`/`enable`, licence plates via `today`/`availability` without login, HTML-style 403 in the API, no `force_ssl`.

**Architecture:** Pundit policy changes plus `Api::ApplicationController` changes. No schema change.

**Tech Stack:** Rails 7.2.3, Pundit 2.5.2, RSpec request and policy specs.

**Spec:** `docs/superpowers/specs/2026-12-02-api-keys-and-authz-hardening-design.md` (section "PR 1")

## Global Constraints

- Branch `fix/api-authz-hardening`. Never commit to `main`, never force-push.
- Run Ruby via rbenv: prefix commands with `PATH=$HOME/.rbenv/shims:$PATH`. Postgres must be running for specs.
- PR title and commit messages stay neutral ("harden API authorization"); do not describe the exploit. No AI attribution trailers.
- Every fix gets a spec that fails before the fix.

## Review Focus

1. Request specs use `login(user)`, which stubs `current_user` AND `pundit_user` on `Api::ApplicationController`. Unauthenticated specs must not call `login`/`login_admin` (put them in a describe without the file-level `before`). Pinned in Task 2.
2. A non-admin calling `change_role` on themselves must leave the DB role unchanged (not just return 403). Pinned in Task 1.
3. A disabled non-admin calling `enable` on themselves stays disabled. Pinned in Task 1.
4. The 403 body follows the existing error shape `{ errors: [{ title, status, code }] }`, status 403, JSON content type. Pinned in Task 1.
5. `today`/`availability` still work for a logged-in regular user (not only admins). Pinned in Task 2.

---

### Task 1: Admin-only `manage?` for role/disable/enable, JSON 403

**Files:**
- Modify: `app/policies/user_policy.rb`
- Modify: `app/controllers/api/v1/users_controller.rb` (`change_role`, `disable`, `enable`)
- Modify: `app/controllers/api/application_controller.rb` (`user_not_authorized`)
- Modify: `app/controllers/api/v1/api_controller.rb` (move `render_json_error` up to `Api::ApplicationController`, keep it callable from V1)
- Modify: `config/locales/en.yml` (`error_messages.not_authorized`: code `40312`, title `"Not authorized"`)
- Test: `spec/policies/user_policy_spec.rb`, `spec/requests/users_spec.rb`

**Interfaces:**
- Produces: `UserPolicy#manage?` -> `user.admin?`. `Api::ApplicationController#render_json_error(status, error_code, extra = {})` (moved, same signature). PR 2 adds `UserPolicy#disable?` and switches `disable` to it.

- [ ] **Step 1: Write failing policy spec** in `spec/policies/user_policy_spec.rb`, `describe '#manage?'`: admin on other user -> `true`; facilities on other user -> `false`; regular user on themselves -> `false`; regular user on other -> `false`.

- [ ] **Step 2: Write failing request specs** in `spec/requests/users_spec.rb`, new `describe 'as a regular user'` with `before { login(user) }` (overrides the file-level `login_admin` since it runs later):
  - `PUT change_role` on `user.id` with `role: 'admin'` -> status 403, `response.content_type` starts with `application/json`, `errors[0][:title] == 'Not authorized'`, `errors[0][:status] == 403`, and `user.reload.role == 'user'`.
  - `PUT disable` on another user -> 403, other user `disabled? == false`.
  - `PUT enable` on themselves after `user.update!(disabled: true)` -> 403, `user.reload.disabled? == true`.
  - Existing admin specs in this file keep passing unchanged.

- [ ] **Step 3: Run, expect FAIL**

Run: `PATH=$HOME/.rbenv/shims:$PATH bundle exec rspec spec/policies/user_policy_spec.rb spec/requests/users_spec.rb`
Expected: failures for `manage?` (NoMethodError) and the regular-user request specs (200 instead of 403).

- [ ] **Step 4: Implement**
  - `UserPolicy#manage?` = `user.admin?`. Fix the comment above `edit?` to say what it does: admin or self; role/disabled are filtered by the controllers' permitted params.
  - `change_role`, `disable`, `enable`: `authorize @user, :manage?`.
  - `user_not_authorized` -> `render_json_error :forbidden, :not_authorized`.
  - Locale key in `en.yml` (and `de.yml` only if it has `error_messages`; it does not today).

- [ ] **Step 5: Run, expect PASS** (same command).

- [ ] **Step 6: Commit** `fix(api): restrict role and disable/enable endpoints to admins; JSON 403`

---

### Task 2: Login required for `today` and `availability`

**Files:**
- Modify: `app/controllers/api/application_controller.rb` (drop `except: %i[today check_availability]` from `require_authentication`)
- Modify: `app/controllers/api/v1/parking_spots_controller.rb` (`today`, `check_availability`)
- Modify: `app/policies/parking_spot_policy.rb`
- Test: `spec/requests/api_authentication_spec.rb` (new), `spec/policies/parking_spot_policy_spec.rb`, `spec/requests/parking_spots_spec.rb`

**Interfaces:**
- Produces: `ParkingSpotPolicy#today?` and `#check_availability?` -> `true` for any user passed in (authentication already happened).

- [ ] **Step 1: Write failing request spec** `spec/requests/api_authentication_spec.rb` (no `login`): `GET api_v1_parking_spots_today_url` -> 401, `errors[0][:title] == 'Authentication required'`, body does not include any `license_plate_number`; same for `GET api_v1_parking_spots_availability_url` with a valid `vehicle_id` and `date: Date.today.to_s` (create a user, vehicle and a reservation on today so a plate would leak).

- [ ] **Step 2: Write policy spec** `#today?` and `#check_availability?` true for admin, facilities, regular user. In `parking_spots_spec.rb` add: `today` as `login(regular_user)` -> 200 (Review Focus 5).

- [ ] **Step 3: Run, expect FAIL**

Run: `PATH=$HOME/.rbenv/shims:$PATH bundle exec rspec spec/requests/api_authentication_spec.rb spec/policies/parking_spot_policy_spec.rb spec/requests/parking_spots_spec.rb`
Expected: 200 instead of 401; NoMethodError on the policy methods.

- [ ] **Step 4: Implement** - `before_action :require_authentication` with no `except`. Replace both `skip_authorization` calls with `authorize ParkingSpot, :today?` / `authorize ParkingSpot, :check_availability?`, called first in the action (before validation returns), so `verify_authorized` holds on error paths.

- [ ] **Step 5: Run, expect PASS** (same command).

- [ ] **Step 6: Commit** `fix(api): require login for today and availability`

---

### Task 3: Enforce HTTPS in production

**Files:**
- Modify: `config/environments/production.rb:49`

- [ ] **Step 1:** Uncomment `config.force_ssl = true`. No `ssl_options` (no exclusions, HSTS defaults).
- [ ] **Step 2: Verify** `RAILS_ENV=production SECRET_KEY_BASE=x DATABASE_URL=postgres://localhost/none PATH=$HOME/.rbenv/shims:$PATH bin/rails runner 'p Rails.application.config.force_ssl' 2>&1 | tail -1` -> `true`. If the runner cannot boot without prod env vars, fall back to `grep -n "^  config.force_ssl = true" config/environments/production.rb` and say so in the PR.
- [ ] **Step 3: Commit** `fix: enforce HTTPS in production`

---

### Task 4: Full suite and PR

- [ ] **Step 1:** `PATH=$HOME/.rbenv/shims:$PATH bundle exec rspec 2>&1 | tail -5` -> 0 failures (pending allowed as before).
- [ ] **Step 2:** `bundle exec rubocop` on changed files if the repo uses it (`ls .rubocop.yml`).
- [ ] **Step 3:** Push `fix/api-authz-hardening` (no force), open PR as `solaris007`, neutral title "Harden API authorization", body lists changes without exploit narrative, references the private advisory ID. Follow `~/.claude/docs/github-pr-followup.md`.
