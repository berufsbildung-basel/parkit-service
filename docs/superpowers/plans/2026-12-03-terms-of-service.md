# Terms of Service Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox syntax.

**Goal:** Public ToS page; every signed-in user must explicitly accept the current version (recorded with version + timestamp) before using the app or API.

**Architecture:** `Terms::CURRENT_VERSION` constant + `User#terms_accepted?`. A `before_action` in `ApplicationController` redirects to `/terms/accept`; `Api::ApplicationController` returns 403 `terms_not_accepted`. `TermsController` serves page, interstitial, accept, decline.

**Tech Stack:** Rails, Devise, RSpec request specs.

**Spec:** task brief (no design doc); API shape follows docs/superpowers/specs/2026-12-02-api-keys-and-authz-hardening-design.md.

## Global Constraints
- English only; Terms text as given by the brief, bracketed values verbatim.
- Disabled users stay as today; the gate adds a check, bypasses none.
- Service-role users (API keys only, cannot log in) are exempt from the gate.

## Review Focus
- Open redirect via stored return path: only local paths accepted.
- Service-user API keys must keep working (exempt).
- Non-GET requests while unaccepted: redirect, return path falls back to root.
- Sign-out and Devise/Okta controllers must not be gated.
- Already-accepted user hitting /terms/accept again: redirect to root.

### Task 1: Model + migration
Files: db/migrate/*_add_terms_to_users.rb, app/models/terms.rb, app/models/user.rb, spec/models/user_terms_spec.rb
- [ ] Failing spec: `terms_accepted?` false for new user; true after `accept_terms!` (sets version + time); false when version differs; true for service role.
- [ ] Migration, `Terms::CURRENT_VERSION = '2026-12-03'`, `User#terms_accepted?`, `User#accept_terms!`; migrate.
- [ ] Spec support: stub `terms_accepted?` true for all examples except `:enforce_terms`.
- [ ] Commit.

### Task 2: Terms page + links
Files: config/routes.rb, app/controllers/terms_controller.rb, app/views/terms/show.html.erb, _navigation, devise sessions/new, spec/requests/terms_spec.rb
- [ ] Failing specs: GET /terms 200 unauthenticated, shows version and fee text; login page and nav link to it.
- [ ] Implement; commit.

### Task 3: Web gate, accept, decline
- [ ] Failing specs (`:enforce_terms`): redirect to /terms/accept; interstitial text; accept records and redirects to original path/root; decline signs out with notice; accepted passes; version bump re-prompts; disabled user unaffected; open-redirect safe; sign-out exempt.
- [ ] Implement `require_current_terms` in ApplicationController, TermsController accept/decline; commit.

### Task 4: API gate
- [ ] Failing specs: session user and API-key user unaccepted get 403 `terms_not_accepted`; accepted passes; service-key passes.
- [ ] Locale `error_messages.terms_not_accepted` (code 40313); before_action in Api::ApplicationController after require_authentication; commit.

### Task 5: Verify
- [ ] Full suite `bundle exec rspec | tail`; rubocop on touched files.
