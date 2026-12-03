# Enterprise IAM SSO and SCIM Provisioning: Microsoft Entra ID

**Lab 2 · SAML single sign-on with group-based app assignment, proven for joiners, movers and leavers, plus the SCIM 2.0 account lifecycle, with Microsoft Graph PowerShell and ServiceNow**
Series: [Lab 1: Joiner/Mover/Leaver](https://github.com/kingsrule50/enterprise-iam-lifecycle-jml-automation) · **Lab 2: SSO + SCIM provisioning** · [Lab 3: Periodic access reviews](https://github.com/kingsrule50/enterprise-entra-access-reviews-governance) · Lab 4: request-driven JML automation with `-WhatIf`, ticket gating, logging and Pester tests (planned)

![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-SAML%20SSO-0078D4?logo=microsoft&logoColor=white)
![SCIM](https://img.shields.io/badge/SCIM-2.0-39C5CF)
![PowerShell](https://img.shields.io/badge/PowerShell-7.7-5391FE?logo=powershell&logoColor=white)
![Microsoft Graph](https://img.shields.io/badge/Microsoft%20Graph-SDK%202.41-0078D4?logo=microsoft&logoColor=white)
![ServiceNow](https://img.shields.io/badge/ServiceNow-Request%20Management-62D84E?logo=servicenow&logoColor=white)
![.NET](https://img.shields.io/badge/.NET-10-512BD4?logo=dotnet&logoColor=white)
![Tests](https://img.shields.io/badge/Acceptance%20tests-11%2F11%20passed-2EA44F)

---

## Executive Summary

In this project I extended the joiner/mover/leaver process from [Lab 1](https://github.com/kingsrule50/enterprise-iam-lifecycle-jml-automation) into a third-party application. I connected a gallery **SAML** application to **Microsoft Entra ID**, required assignment, and granted access through **one security group** instead of individual users. Every change started from an approved **ServiceNow** request, and I proved each outcome in Entra's own **sign-in logs**, not just in configuration screens.

I then tested the second half of application lifecycle: **SCIM 2.0**, the protocol Entra uses to create and deactivate accounts inside an application. I ran Microsoft's SCIM reference endpoint locally, moved it from an out-of-support .NET version to **.NET 10**, and proved create, read, deactivate, and rejection of unauthenticated calls.

| Test | Result |
| --- | --- |
| Assigned user (joiner) signs in | **0** (SAML assertion issued) |
| Unassigned user | **AADSTS50105** (denied) |
| Mover, after removal from the group | **AADSTS50105** (denied, account still enabled) |
| Leaver, disabled and sessions revoked | **AADSTS50057** (blocked) |
| SCIM create / read / deactivate | Created, returned, **active = false** |
| SCIM call without a token | **HTTP 401** |
| Acceptance tests | **11/11 passed** |

The lab also surfaced issues worth knowing before an app goes to production (see [Findings](#findings)):

1. The SCIM reference sample pulls in packages with **critical** and **high** severity vulnerabilities, and exposes an anonymous token route in Development mode.
2. Gallery SAML apps that define their own role **reject the "Default Access" assignment**.
3. The **email claim is empty** for users without a mailbox, so an app keyed on email would fail where one keyed on the Name ID works.

---

## The Problem This Lab Solves

Directory changes (Lab 1) only matter if the applications follow them. In practice:

- **App access is granted one user at a time,** so nobody can say who has access or why.
- **Movers keep app access** after they change role, because the app was never part of the transfer.
- **Leavers keep sessions or accounts** in SaaS apps long after their directory account is disabled.
- **"It's configured" isn't proof.** Auditors want to see who could sign in, who was refused, and when.
- **Provisioning is often skipped,** so accounts inside the app are created by hand and never deactivated.

I built this lab to show a repeatable answer: **request → group-based assignment → proven sign-in outcome → SCIM lifecycle → evidence → closed ticket**.

---

## Architecture and Workflow

![SSO and SCIM provisioning architecture: ServiceNow requests drive group changes from a PowerShell workstation; the group is assigned to a gallery SAML app in Entra ID; sign-in outcomes and a local SCIM endpoint feed the evidence](docs/architecture.svg)

**Scope boundary:** this ran in a shared Microsoft 365 development tenant with cloud-only test identities. Hybrid sync (AD DS with Entra Connect or Cloud Sync) is out of scope, because enabling it changes the whole shared tenant; I plan it as a separate lab in a tenant I control. ServiceNow approvals are simulated in a Personal Developer Instance. SCIM was proven against a local endpoint; live Entra-to-SCIM provisioning was **not** performed (see [Validation Results](#validation-results)).

---

## Technology

| Area | What I used |
| --- | --- |
| Identity provider | Microsoft Entra ID: enterprise applications, SAML SSO, app roles, group-based assignment, sign-in logs |
| Application | Microsoft Entra SAML Toolkit (gallery SAML 2.0 service provider) |
| Provisioning | SCIM 2.0: Microsoft's SCIM reference endpoint, retargeted to .NET 10, running in WSL Ubuntu |
| Automation | PowerShell 7.7, Microsoft Graph PowerShell SDK 2.41.0, shared helper module with a private state file |
| ITSM | ServiceNow PDI: a catalog item I built (JML Access Request, 6 variables), requests, catalog tasks |
| Workstation | Windows 11 Pro with Smart App Control on; WSL Ubuntu for the SCIM host |

**Least privilege note:** the lab needs **Cloud Application Administrator**, **User Administrator** and **Groups Administrator**. My account in the shared tenant holds broader standing roles; in production I would activate these just-in-time through PIM.

---

## Lab Design

| Item | Value |
| --- | --- |
| Riley Patel (`jml.sso.rpatel`) | Joiner, then mover: loses the app |
| Jamie Kim (`jml.sso.jkim`) | Joiner, then leaver: disabled and blocked |
| Taylor Nguyen (`jml.sso.tnguyen`) | Never assigned: the denied-access control |
| Access group | `JML-LAB-SSO-Users` (security group, with an owner from day one) |
| Application | `JML-LAB-SAML-Toolkit`, assignment required, role `msiam_access` |
| Name ID | `user.userprincipalname`, email address format |
| Tickets | RITM0010001 (Joiner), RITM0010002 (Mover), RITM0010003 (Leaver) |

**Safety rules I followed in the shared tenant:**

- I created only `JML-LAB-*` apps and groups and `jml.sso.*` users, and never touched existing apps, Conditional Access, MFA or sync settings.
- A pre-flight check confirmed no other SAML Toolkit instance existed, because the Toolkit's fixed identifier allows only one per tenant.
- Every write ran inside a block that first confirmed the approved tenant (`Assert-LabTenant`), so a failed check stopped the whole block.
- I left Department and Country empty so the test users wouldn't fall into the tenant's dynamic groups.
- Object IDs, the tenant ID, certificates and evidence stayed in `private/`, which was git-ignored before anything was created.

---

# Implementation

## 1. Test identities and an owned access group

I created three cloud-only personas and the security group that controls access to the app. Lab 1 found an ownerless group, so this one got an owner at creation.

![Test identities and group](screenshots/01-test-identities-and-group.png)

## 2. SAML trust between Entra ID and the application

I added the SAML Toolkit from the gallery, required assignment, and configured the trust in the order that actually works: save the standard values first (which creates the real signing certificate), give the app Entra's Login URL, Identifier and certificate, then switch Entra's Reply URL and Sign-on URL to the app's configuration-specific values. I confirmed the downloaded certificate's thumbprint matched the portal.

![Basic SAML configuration](screenshots/02-saml-basic-configuration.png)

## 3. Requests and group-based assignment (RITM0010001)

I built the **JML Access Request** catalog item, raised one request per lifecycle stage, then assigned the app **once** to `JML-LAB-SSO-Users`. From then on, a joiner, mover or leaver is just a group membership change.

![Group assigned and joiners added](screenshots/03-group-assignment-and-members.png)

---

## 4. Joiner: allowed and denied sign-ins

Riley signed in through Entra and reached the application. Taylor, never assigned, authenticated successfully but was refused at authorization.

![Riley signed in through SAML](screenshots/04-successful-saml-signin.png)
![Taylor denied: AADSTS50105](screenshots/05-unassigned-user-denied.png)
![Sign-in log: 0 and 50105](screenshots/05b-signin-log-joiner.png)

## 5. Mover (RITM0010002)

I removed Riley from the group. His account stayed enabled, but a fresh sign-in to the app now returned **50105**. Same user, same password, same app: only the group changed.

![Mover: access removed and denied](screenshots/06-mover-access-removed.png)

## 6. Leaver (RITM0010003)

I disabled Jamie first, then revoked sign-in sessions, then removed the membership. Every sign-in with the correct password returned **50057**.

![Leaver blocked: AADSTS50057](screenshots/07-leaver-blocked.png)

---

## 7. SCIM 2.0 account lifecycle

The SAML Toolkit doesn't implement SCIM, so I ran Microsoft's SCIM reference endpoint locally. Windows Smart App Control blocked my locally built, unsigned DLL, and I chose not to disable a protection that can't be turned back on, so I ran the endpoint in **WSL Ubuntu** instead, retargeted from .NET Core 3.1 to **.NET 10** with no code changes. It listened on `localhost` only, and PowerShell on Windows called it.

![SCIM user created and read](screenshots/08-scim-user-created.png)

Deactivation is the operation Entra sends when a user is unassigned or disabled. The endpoint also refused a request with no token.

![SCIM user deactivated, anonymous call rejected](screenshots/09-scim-user-deactivated.png)

---

## 8. Evidence and closure

Every stage left a snapshot tied to its ticket, and the sign-in log confirms each outcome in time order.

![Evidence table](screenshots/10-evidence-table.png)

Each request was closed with its catalog tasks and a work note carrying the evidence.

![Tickets closed](screenshots/11-servicenow-tickets-closed.png)

---

## Validation Results

| Ticket | Persona | Change | Snapshot (enabled / in group / app access) | Sign-in result |
| --- | --- | --- | --- | --- |
| RITM0010001 | Riley | Added to group | True / True / True | **0** |
| RITM0010001 | Jamie | Added to group | True / True / True | (not used) |
| (control) | Taylor | Never assigned | True / False / False | **50105** |
| RITM0010002 | Riley | Removed from group | True / False / False | **50105** |
| RITM0010003 | Jamie | Disabled, revoked, removed | False / False / False | **50057** |

**SCIM:** create (active = true), read (same id), deactivate (active = false), and a call without a token rejected with **HTTP 401**.

**Not performed:** live Entra-to-SCIM provisioning. It needs a public HTTPS endpoint, the anonymous token route removed, and the vulnerable packages replaced (Findings F1, F2). I would rather state that clearly than expose an unsafe endpoint to claim the result.

Full test cases: [docs/test-results.md](docs/test-results.md)

---

## Findings

| # | Finding | Detected | Risk | Recommendation |
| --- | --- | --- | --- | --- |
| F1 | SCIM reference sample depends on packages with known **critical** (Kestrel.Core 2.2.0, System.Drawing.Common 4.7.0), **high** (Newtonsoft.Json 12.0.2) and moderate (JWT 5.6.0) vulnerabilities | NuGet audit at build | High if exposed | Keep it on localhost; replace the packages before any real use |
| F2 | In Development mode the sample issues a token to **any caller** at `/scim/token` and relaxes token validation | Source review | Critical if exposed | Remove the controller and validate issuer, audience and signing key |
| F3 | Assigning "Default Access" to a gallery app that defines its own role fails: *Permission being assigned was not found on application* | Step 10 failed safely | Low (blocks rollout) | Read the app's roles and assign its enabled role (`msiam_access`) |
| F4 | The **emailaddress** claim (`user.mail`) is empty for users without a mailbox | Claim review | Medium | Key the app on the Name ID (UPN), not on email |
| F5 | Session revocation invalidates refresh tokens, but **existing app sessions can outlive it** | Design review | Medium | Disable first, revoke second, and prove with a fresh sign-in |

---

## What I Learned (Troubleshooting)

- **Certificate downloads stay greyed out until Basic SAML Configuration is saved,** and the first save replaces the placeholder certificate. I verified the thumbprint before trusting the app's configuration.
- **Gallery apps can have exactly one valid role.** Reading `AppRoles` instead of assuming "Default Access" fixed the assignment.
- **Authentication and authorization are different failures:** Taylor and Riley-as-mover typed the right password and still got 50105; Jamie got 50057 because the account itself was refused.
- **Sign-in log queries can time out without a date range.** Adding `createdDateTime ge` to the filter made them return in seconds.
- **Smart App Control blocks unsigned code you build yourself.** I moved the SCIM host to WSL rather than permanently weakening the workstation.
- **The SCIM sample built on .NET 10 with only a target-framework change,** but the build output is also where the package vulnerabilities showed up.

More detail: [docs/troubleshooting.md](docs/troubleshooting.md)

---

## Repository Structure

```
enterprise-entra-sso-scim-provisioning/
├── README.md
├── docs/
│   ├── architecture.svg       architecture and workflow diagram
│   ├── test-results.md        11 acceptance tests and evidence
│   └── troubleshooting.md     errors met during the build and their fixes
├── scripts/
│   └── SsoLabHelpers.ps1      state file, tenant check, evidence snapshots, sign-in log query
└── screenshots/               01 … 11 (sanitized)
```

Tenant identifiers, the SAML certificate, raw evidence and the state file stay in `private/`, which is excluded by `.gitignore` and never committed.

---

## Skills Demonstrated

- **SAML 2.0 SSO** with Microsoft Entra ID: trust configuration, certificates, Name ID and claims
- **Group-based application assignment** with assignment required, the enterprise pattern for app access
- **Proving access decisions** from Entra sign-in logs (0, 50105, 50057) rather than configuration alone
- **SCIM 2.0** account lifecycle: create, read, deactivate, and authentication enforcement
- **Microsoft Graph PowerShell:** users, groups, app roles, session revocation, sign-in logs
- **ServiceNow request management:** building a catalog item, one request per lifecycle stage, task closure with evidence
- **Secure engineering judgement:** pre-flight checks in a shared tenant, fail-closed scripts, no exposure of a vulnerable sample, no weakening of workstation protections

---

## Why This Matters

Most access incidents in SaaS don't come from the directory; they come from applications that never heard about the change. In this lab, access to the app is controlled by one group, every change is backed by a ticket, and every outcome is proven by the identity provider's own logs. The SCIM work shows the other half: when the directory says someone is gone, the account inside the application has to go too.

Lab 1 made directory changes correctly. This lab carries them into the applications. [Lab 3](https://github.com/kingsrule50/enterprise-entra-access-reviews-governance) catches whatever still slips through.
