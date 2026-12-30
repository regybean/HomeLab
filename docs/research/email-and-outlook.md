# Email and Outlook integration

Researched 2026-12-30. Goal: show the Outlook calendar on the dashboard, and have the assistant read Outlook and Gmail email and flag the important messages.

## Short answers

1. **Which kind of Outlook account is it? This decides everything.** A personal account (outlook.com, hotmail, live) works with free tools. A work account (Microsoft 365 tenant, for example at the user's employer) needs a tenant admin's consent for any third-party app, including Claude's own Microsoft 365 connector. Sending corporate email to outside LLMs (OpenRouter, Jev) almost certainly breaks a large consultancy's data policy. **Do not pipe work email into this system.** For a work calendar, at most publish an ICS link, and only if the tenant allows it and policy permits.
2. **Claude's built-in connectors are the zero-code path for chat.** Gmail, Google Calendar and Microsoft 365 (personal accounts included) are available on the Free plan. They are directory connectors, not custom ones, so they should not use up the Free plan's one custom connector slot (inferred, not stated). Limit: they only work when you ask in the Claude app. They cannot push "you have an important email" on their own.
3. **For proactive triage plus the dashboard, the fewest moving parts are:**
   - Gmail: HA's built-in IMAP integration with a Gmail app password. It fires an `imap_content` event per new mail, with subject, sender and the first 2 KB of the body.
   - Outlook personal: IMAP is not an option, because Microsoft removed basic auth and HA's IMAP has no OAuth. Use Microsoft Graph via the `MS365-Mail` / `MS365-Calendar` HACS integrations, or ~50 lines of Python with MSAL device-code flow in the FastMCP service.
   - Calendars: publish an ICS link (Outlook "Publish a calendar", Google "secret address") and load it with HA's built-in Remote Calendar integration. No OAuth needed.
4. **Gmail API with your own Cloud project:** in "Testing" mode, refresh tokens expire after 7 days (confirmed). Switch the app to "In production" and leave it unverified. Apps under 100 users skip verification, and you click through an "unverified app" warning once. Or use Google's "Personal mode" if it is offered: no verification and no warning (new and one-time, see below). IMAP with an app password skips all of this.
5. **Triage cost is trivial.** At 100 emails/day, classifying sender + subject + snippet costs about $0.06/month with Jev or $0.09 with DeepSeek v4.1 Flash. Sending the full body (~2k tokens) is $0.25 to $0.31. Store only the label and a one-line summary.

## 1. Outlook: personal vs work

### Personal (outlook.com, hotmail, live)

- **Graph access works with delegated scopes** `Mail.Read`, `Calendars.Read`, `offline_access`. Users can consent to these themselves (no admin).
- **App registration:** since June 2024 all new app registrations must live inside a directory. A personal Microsoft account can no longer register a directory-less app. Fix: create a free Entra tenant (a free Azure account does this), register the app there, and set supported account types to include "personal Microsoft accounts". https://learn.microsoft.com/en-us/entra/identity-platform/reference-breaking-changes and https://learn.microsoft.com/en-us/answers/questions/1663127/question-regarding-notification-about-being-requir . Whether a credit card is needed for the free Azure signup today is **unverified**.
- **Device-code flow** supports personal accounts via the `/consumers` or `/common` endpoint. You get a refresh token if you request `offline_access`. The user has 15 minutes to enter the code. The app needs "Allow public client flows" enabled (standard setting, not re-checked here). https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-device-code
- **Refresh token lifetime:** 90 days for non-SPA public and confidential clients, and each use issues a fresh token. A service that refreshes at least every few weeks never needs re-login, unless the password changes (this revokes password-based public-client tokens) or you revoke access. https://learn.microsoft.com/en-us/entra/identity-platform/refresh-tokens
- **IMAP is dead for outlook.com:** Microsoft removed basic auth on 16 Sept 2024. Only OAuth clients work. https://support.microsoft.com/en-us/office/f4202ebf-89c6-4a8a-bec3-3d60cf7deaef . HA's IMAP docs say Microsoft 365/Live are not supported because the integration has no OAuth2. https://www.home-assistant.io/integrations/imap/
- **Calendar ICS:** Outlook.com > Settings > Calendar > Shared calendars > Publish a calendar. Pick the detail level and you get HTML and ICS links. Anyone with the link can read it. https://support.microsoft.com/en-gb/outlook/share-your-calendar-in-outlook-com

### Work (Microsoft 365 tenant)

- **Consent:** by default Entra lets users consent to apps for their own mailbox. Microsoft recommends tenants restrict this to verified publishers, or disable it and use an admin consent workflow. https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/configure-user-consent . Large enterprises almost always restrict it, so expect a personal app registration to be blocked or to raise an admin request (**unverified for the specific tenant**).
- **Claude's Microsoft 365 connector for work accounts** needs "a Microsoft Entra Global Administrator ... to grant a one-time consent" in every tenant. Not realistic for a corporate tenant. https://support.claude.com/en/articles/15183774-connect-to-microsoft-365
- **Policy risk (strong flag):** sending client or corporate email content to OpenRouter, Jev or the Claude consumer app means moving employer data to unapproved third parties. Jev has zero data retention only on enterprise plans (https://docs.typesafe.ai/legal). At a large consultancy this is very likely a breach of acceptable use and client confidentiality terms, and it may be logged by DLP. Even a token on a home laptop holding mailbox access is a security finding. **Recommendation: keep work email out entirely.**
- **Work calendar via ICS:** Outlook on the web > Settings > Calendar > Shared calendars > Publish a calendar. "Published calendars are viewable by anyone with the link." https://support.microsoft.com/en-us/office/introduction-to-publishing-internet-calendars-a25e68d6-695a-41c6-a701-103d44ba151d . Admins control this through Exchange sharing policies. If the "Publish a calendar" section is missing, it is blocked (community answer, https://learn.microsoft.com/en-us/answers/questions/5699139/how-to-get-the-url-or-ics-of-a-calendar). Even when it is available, publishing meeting titles to a public URL may break policy. A safer option is "Can view when I'm busy" (availability only), which gives free/busy blocks on the dashboard without titles. Check employer policy first.
- **Remote Calendar caveat:** one HA issue reports an Office 365 ICS failing with "Invalid .ics file" (core 2025.4). Resolution **unverified**. https://github.com/home-assistant/core/issues/142164

## 2. Gmail

- **Testing mode = 7-day tokens.** Confirmed: an external app in "Testing" status "is issued a refresh token expiring in 7 days" unless it only asks for name/email/profile. Other ways tokens die: unused for 6 months, or a password change when the token has Gmail scopes. Limit of 100 refresh tokens per account per client. https://developers.google.com/identity/protocols/oauth2
- **Avoid it by publishing to "In production" without verification.** Google: apps for fewer than 100 users can skip verification. Users see the unverified warning and can click through it. Google also lists a **Personal mode**: "restricted exclusively to the creator's Google Account", which skips verification and the warning screen, and is a one-time choice. https://support.google.com/cloud/answer/13464323 . Restricted scopes like `gmail.readonly` normally need a security assessment, but only once you go through verification. Under 100 users you never get there. https://support.google.com/cloud/answer/13464321 . HA's own Google guide says the same: publish the app, "otherwise, your credentials will expire every 7 days". https://www.home-assistant.io/integrations/google/
- **IMAP + app password (simpler):** still supported as of this page, but "aren't recommended". Needs 2-Step Verification. Revoked on password change. Not available on accounts that use only security keys or Advanced Protection. https://support.google.com/mail/answer/185833 . HA's IMAP docs give `imap.gmail.com:993` with a 16-character app password. Risk: Google could remove app passwords later (**unverified timeline**). An app password grants full mailbox access, including send via SMTP, so it is broader than `gmail.readonly`.
- **Google Calendar ICS:** Settings > calendar > Integrate calendar > "Secret address in iCal format". Read-only, and resettable if leaked. https://support.google.com/calendar/answer/37648

## 3. Ready-made options

### Home Assistant

| Integration | What it does | Auth | Notes |
|---|---|---|---|
| IMAP (core) | Unread-count sensor plus `imap_content` event per new mail (sender, subject, date, first 2048 bytes of text, optional headers). IMAP push by default. `imap.fetch` action gets the full body. | Password / app password only | Gmail yes. Outlook.com and M365 no. https://www.home-assistant.io/integrations/imap/ |
| Google Calendar (core) | Calendar entities, events | Own Cloud project, OAuth | Publish app to avoid 7-day expiry. https://www.home-assistant.io/integrations/google/ |
| Remote Calendar (core) | Reads any ICS URL into a calendar entity | None | Best for Outlook/Google ICS links. https://www.home-assistant.io/integrations/remote_calendar |
| MS365-Calendar (HACS, RogerSelwyn) | Outlook calendar via Graph | Own Entra app registration | 100 stars, pushed 2026-12-29. https://github.com/RogerSelwyn/MS365-Calendar . Support for personal accounts not stated on the config page (**unverified**). |
| MS365-Mail (HACS, RogerSelwyn) | Outlook mail sensors via Graph | Own Entra app registration | 19 stars, pushed 2026-12-29. https://github.com/RogerSelwyn/MS365-Mail |
| HomeAssistant-OutlookCalendar (BottlecapDave) | Outlook calendar | Graph | Archived, 2021. Skip. |

### Open-source MCP servers (stars and last push via GitHub API, 2026-12-30)

| Repo | Stars | Last push | Status |
|---|---|---|---|
| taylorwilsdon/google_workspace_mcp | 3712 | 2026-12-30 | Active. Gmail, Calendar, Drive, etc. https://github.com/taylorwilsdon/google_workspace_mcp |
| Softeria/ms-365-mcp-server | 1245 | 2026-12-30 | Active. Graph mail and calendar. https://github.com/Softeria/ms-365-mcp-server |
| ryaker/outlook-mcp | 472 | 2026-12-26 | Active. https://github.com/ryaker/outlook-mcp |
| GongRzhe/Gmail-MCP-Server | 1171 | 2025-08 | Archived. Skip. |
| elyxlz/microsoft-mcp | 56 | 2025-06 | Stale. |

On the Free plan these would compete for the single custom connector slot, unless mounted behind our own FastMCP gateway. FastMCP can proxy or mount other MCP servers (not re-checked here). For our use, a few Graph/Gmail calls inside the existing gateway is less work than running a whole extra server.

### Claude built-in connectors

- **Gmail and Google Calendar:** "available for all users on Claude and Claude Desktop" (Free included). Search/read mail, read events, plus write actions. https://support.claude.com/en/articles/10166901-use-google-workspace-connectors
- **Microsoft 365:** all plans. Personal outlook.com accounts supported on Free/Pro/Max/Ultra (Outlook mail and calendar, OneDrive). Work accounts need Global Admin consent. Set up on web, then it works on iOS. https://support.claude.com/en/articles/15183774-connect-to-microsoft-365 and https://claude.com/changelog/microsoft-365-personal-accounts
- **Custom connector limit:** "Free users are limited to one custom connector." https://support.claude.com/en/articles/11176164-use-connectors-to-extend-claude-s-capabilities . The built-ins are not custom connectors, so they should not count (inferred, **unverified**).
- **Gaps:** pull only (no proactive alerts). Not usable from the HA voice satellite or dashboard. Mail content goes to Anthropic (fine for personal mail).

## 4. Important-email triage

### Approach

1. **Fetch.**
   - Gmail: the HA IMAP event on new mail, or the gateway polling IMAP every 15 min.
   - Outlook personal: the gateway polls Graph `/me/messages?$filter=receivedDateTime ge {last}&$select=from,subject,bodyPreview` every 15 min. `bodyPreview` is the first 255 chars of the body (standard Graph field, not re-checked here).
2. **Pre-filter without an LLM:**
   - Drop mail Gmail already labels Promotions/Social (`X-GM-LABELS` or the API `CATEGORY_*` labels).
   - Drop newsletters (List-Unsubscribe header).
   - Mark allowlisted senders important. This removes maybe 60 to 80% of volume (estimate, **unverified**).
3. **Classify the rest with one typed call.**
   - Jev Choice question: `important / later / ignore` over sender + subject + snippet. It returns a choice plus probabilities, so you can set a confidence threshold. Text input is supported. https://docs.typesafe.ai , pricing https://docs.typesafe.ai/models.md (from earlier research: $0.042/M input, output free).
   - Fallback: DeepSeek v4.1 Flash on OpenRouter with JSON output.
4. **Store** only message id, sender, subject, label and a one-line summary in SQLite. No bodies.
5. **Surface it:**
   - Dashboard card: "N important" plus subjects.
   - Morning voice brief.
   - Optional HA phone notification for `important` with confidence > 0.8.
   - A one-line summary per important mail can come from one daily batched call (~20 mails, ~3k tokens). Cost is negligible.

### Cost table (per month, 30 days, no pre-filter, so worst case)

Assumptions: snippet mode is ~500 input tokens per mail (prompt + sender + subject + 255-char preview). Full mode is ~2000. Output is ~20 tokens. Prices are from the OpenRouter models API, 2026-12-30.

| Model | $/M in | $/M out | 50/day snippet | 100/day snippet | 100/day full body |
|---|---|---|---|---|---|
| Jev (TypeSafe) | 0.042 | free | $0.03 | $0.06 | $0.25 |
| DeepSeek v4.1 Flash | 0.05 | 0.24 | $0.05 | $0.09 | $0.31 |
| GPT-5 nano | 0.05 | 0.40 | $0.05 | $0.10 | $0.32 |
| Gemini 3.1 Flash Lite | 0.25 | 1.50 | $0.23 | $0.47 | $1.59 |

Snippet mode with Jev or DeepSeek uses under 5% of the £2/month budget. Avoid full-body Gemini.

## 5. Recommendation

**If Outlook is personal:**
- Calendar: publish the ICS link and add it with Remote Calendar. Zero code.
- Mail: one Entra app in a free tenant, MSAL device-code login once, and the gateway polls Graph every 15 min. Token store is a file on the laptop.
- Chat: also enable Claude's built-in Microsoft 365 connector for ad-hoc "search my email" questions. It is free and does not use the custom slot (inferred).

**Gmail:**
- Mail: HA IMAP integration + app password, with the event feeding the gateway's classifier. This avoids Google Cloud entirely.
- If you ever need the Gmail API, use a Cloud project in Personal mode or "In production" unverified.
- Calendar: secret iCal address + Remote Calendar.
- Chat: Claude's built-in Gmail connector.

**If Outlook is work:**
- Do not integrate mail.
- Calendar: only if the tenant shows "Publish a calendar" and policy allows. Prefer availability-only, so the dashboard shows busy blocks.
- Otherwise, show nothing, or enter key work events by hand.

## Open questions / unverified

- Which account type is the Outlook one? Confirm.
- Does the employer allow publishing the work calendar, even as free/busy?
- Do the built-in Claude connectors count against the Free plan's custom connector limit? Inferred no.
- Does a free Azure signup still need a card, and is an Entra tenant created with it automatically?
- Does MS365-Calendar/MS365-Mail support personal accounts? Not stated on the config page.
- Does HA Remote Calendar parse Outlook ICS reliably today? 2025 issue unresolved in sources seen.
- Is "Personal mode" for Google OAuth available to all consumer accounts, and can it be undone? The page says it is a one-time choice.
- Google app password long-term support: no deprecation notice found, but it is discouraged.
- Is the pre-filter reduction estimate (60 to 80%) right? Measure on real mail.
- Graph `bodyPreview` length and the "Allow public client flows" setting were not re-checked against current docs.
