# Test Results - SSO and SCIM Provisioning (Lab 2)

**Run:** 2–3 December 2026
**Tickets:** RITM0010001 (Joiner), RITM0010002 (Mover), RITM0010003 (Leaver)
**Application:** JML-LAB-SAML-Toolkit (gallery SAML app, assignment required, role `msiam_access`), assigned to `JML-LAB-SSO-Users`

## Acceptance tests

| # | Test | Expected | Evidence | Result |
|---|------|----------|----------|--------|
| SSO-01 | SAML trust between Entra ID and the Toolkit | Toolkit accepts the Entra assertion | Riley reached the app as `jml.sso.rpatel@…` | Pass |
| SSO-02 | Assigned user (Riley, joiner) signs in | errorCode 0 | Sign-in log 2026-12-03 04:23:34 UTC | Pass |
| SSO-03 | Unassigned user (Taylor) | AADSTS50105 | Sign-in log 04:31:19 UTC | Pass |
| SSO-04 | Mover (Riley) removed from the group | Fresh sign-in denied with 50105; account still enabled | Snapshot Mover-After; sign-in log 17:00:11 UTC | Pass |
| SSO-05 | Leaver (Jamie) disabled, sessions revoked, removed | Sign-in blocked with 50057 | Snapshot Leaver; sign-in log 17:40:32 UTC onward | Pass |
| SSO-06 | Every change recorded against its ticket | Baseline, Joiner, Mover-Before/After, Leaver rows tied to RITMs | 8 snapshot rows | Pass |
| SSO-07 | Tickets closed with evidence | 3 RITMs Closed Complete, catalog tasks closed with notes | ServiceNow list view | Pass |
| SCIM-01 | POST /scim/Users | User created with a unique id | id returned, active = true | Pass |
| SCIM-02 | GET /scim/Users/{id} | Same user returned | Same id | Pass |
| SCIM-03 | PATCH active = false | User deactivated | active = false | Pass |
| SCIM-04 | Request without a bearer token | Rejected | HTTP 401 | Pass |
| SCIM-05 | Live Entra-to-SCIM provisioning (optional) | Proven by provisioning logs and endpoint state | Not performed: gates not met (public HTTPS, hardened token validation, patched packages) | Not run |

## Access snapshots

| Ticket | Stage | Identity | Enabled | In group | App access |
|--------|-------|----------|---------|----------|------------|
| RITM0010001 | Baseline | Riley | True | False | False |
| RITM0010001 | Baseline | Jamie | True | False | False |
| RITM0010001 | Baseline | Taylor | True | False | False |
| RITM0010001 | Joiner | Riley | True | True | True |
| RITM0010001 | Joiner | Jamie | True | True | True |
| RITM0010002 | Mover-Before | Riley | True | True | True |
| RITM0010002 | Mover-After | Riley | True | False | False |
| RITM0010003 | Leaver | Jamie | False | False | False |

## Sign-in outcomes (Entra sign-in logs, UTC)

| Time | User | Code | Meaning |
|------|------|------|---------|
| 2026-12-03 04:23:34 | Riley | 0 | Signed in; SAML assertion issued |
| 2026-12-03 04:31:19 | Taylor | 50105 | Not assigned to the application |
| 2026-12-03 17:00:11 | Riley | 50105 | Removed from the group (mover) |
| 2026-12-03 17:40:32 | Jamie | 50057 | Account disabled (leaver); repeated at 17:41, 17:43, 17:45 |

Interrupted steps also appear in the log and are expected: 50126 (mistyped password), 50055 (forced change of the temporary password), 50140 ("Stay signed in?" prompt).

## SCIM environment

| Item | Value |
|------|-------|
| Sample | AzureAD/SCIMReferenceCode, commit d8f1232 (10 Nov 2026) |
| Change | Target framework netcoreapp3.1 → net10.0, no code changes |
| Runtime | .NET SDK 10.0.115 in WSL Ubuntu 26.04 |
| Endpoint | http://localhost:5000, Development environment, localhost only |
| Build | 0 errors, 27 warnings (code analysis and NuGet vulnerability warnings, see Findings F1) |
