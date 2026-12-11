# The Business Nest — project handoff

## Project status and scope

The Business Nest is a planned business-discovery hub for Nyendwana Techworks. Any standalone demo is fictional and illustrative only: this is not a live service. The demo does not process real payments, send real messages, or provide real account management. Do not present it as accepting businesses, subscriptions, orders, or reviews.

This README records agreed product decisions, open questions, safety requirements, and practical next steps. It is a durable handoff, not evidence that the service has been built, reviewed, or launched.

## Agreed product decisions

- **Listing fee:** R50 per month, with up to 10 posts per business each month.
- **Ad-free:** Keep the experience free of advertising.
- **Business-managed content:** Owners manage their own business profile and posts. A business must start paying when it creates or submits content; the precise billing trigger remains to be confirmed before implementation.
- **Approval:** Trio reviews and approves every post before it becomes public.
- **Browsing:** Visitors can browse without creating an account.
- **Profiles and posts:** Each business has its own profile introducing the business. Each post can show media, a product description, and optionally a price and contact details.
- **Enquiries:** Each business can show a WhatsApp button linking directly to that business.
- **Website pathway:** The business profile should prominently invite the owner to “step out of the nest” and get a website through Nyendwana Techworks, linking to the website creation process.
- **Engagement:** Visitors can like posts. Business profiles can receive star ratings and optional written reviews limited to 50 characters. There is no general comment section.
- **Review controls:** Businesses can turn off new written reviews on their profile. Existing reviews stay visible; ratings and post likes continue. Visitors need a way to report inappropriate reviews.
- **Renewal choice:** Businesses can choose automatic renewal or manual payment each month.
- **Expiry:** An expired business cannot publish new posts. Existing posts remain public for 50 days after subscription expiry, then are removed. Give the business notice before removal.

## Product flows to support

- **Visitor:** Browse profiles and posts without an account; use a business’s WhatsApp link; like posts; submit a rating and, where enabled, an optional short review; report an inappropriate review.
- **Business owner:** Create and manage a profile and posts; select renewal preference; pay or renew; manage whether new written reviews are accepted; view subscription status, post allowance, expiry date, and removal notice.
- **Moderator:** Review submitted posts, approve or reject them with a recorded reason, handle review reports, and audit moderation actions.
- **Website enquiry:** Follow the prominent profile CTA into Nyendwana Techworks’ website creation process.

## Unresolved decisions — settle before development or launch

### Billing and subscription operations
- Choose and verify the payment provider and its recurring-payment support. Confirm how manual monthly payments will work.
- Define exactly when billing starts: account creation, profile creation, first post submission, or another point. This must align with the decision that payment starts when a business creates or posts content.
- Decide billing dates, renewal reminders, failed-payment grace period, cancellation flow, refund policy, chargebacks, receipts, and how automatic renewal is authorised and stopped.
- Define what happens to drafts, pending posts, profile pages, likes, ratings, and reviews during expiry and after the 50-day retention period. Confirm whether the retention period begins at the end of paid access and which time zone controls the deadline.
- Specify whether unused post quota rolls over (recommended default: no) and whether edits, rejected submissions, reposts, or deleted posts consume quota. Clarify what counts as a post and whether the 10-post allowance resets by calendar month or subscription month.

### Content, media, and moderation
- Decide supported media types and formats, video maximum file size and duration, image limits, upload count per post, and whether video is included in the R50 fee. Video size limit is not yet decided.
- Set content rules, prohibited-content examples, business identity checks (if any), moderation response expectations, appeal handling, and escalation for urgent or harmful material.
- Decide whether profile edits, prices, contact details, and media changes need approval, and what existing public content does when edited.
- Define how star ratings are moderated, whether ratings can be edited or removed, how reports are assessed, and how to prevent review manipulation or retaliation.

### Privacy, abuse, and operations
- Identify the minimum personal and business data collected, purposes, lawful basis, access controls, retention periods, deletion/export process, privacy notice, and contact for privacy requests.
- Decide safeguards for phone numbers and WhatsApp links, impersonation, spam, malicious uploads, harmful links, scraping, harassment, and fraudulent businesses.
- Define age/eligibility requirements, account recovery, owner verification, moderator access, audit logs, backups, incident response, and support contact.
- Confirm hosting, domain, storage, bandwidth, upload scanning, security updates, availability expectations, and ongoing operating costs before promising service levels.

## Safety and implementation requirements

- Keep the demo visibly labelled **fictional demo — no real payments, accounts, messages, or submissions**. Use invented businesses, people, products, prices, contact details, and reviews; do not expose real personal data.
- Do not collect or store card details directly. Use a verified provider-hosted or tokenised payment flow, validate payment status server-side, verify webhook signatures, prevent replay and duplicate processing, and reconcile subscription state against provider records. Never unlock paid features based only on a browser callback or client-side flag.
- Enforce owner and moderator permissions on the server. Validate and limit uploads by type and size, scan where feasible, store files safely, and prevent executable content and unsafe external links.
- Apply rate limits and abuse controls to sign-up, uploads, likes, ratings, reviews, reports, and WhatsApp-link changes. Keep an auditable moderation and subscription history with access restricted to authorised staff.
- Show clear fees, renewal choice, billing cadence, cancellation instructions, expiry dates, content-retention rules, and removal notices before a business commits. Do not imply a refund or grace-period policy until it is approved.
- Provide an accessible reporting route and a process to review reports promptly. Preserve evidence needed for moderation while applying a documented retention policy.
- Test subscription state transitions, quota boundaries, permissions, expiry notices, timed removal, accessibility, mobile layouts, backups, and recovery before any real launch.

## Recommended next actions

- Approve the unresolved commercial rules: billing start, renewal and cancellation, refunds, payment failure, quota accounting, and expiry behaviour.
- Choose a payment provider only after verifying recurring billing, manual payment support, settlement, fees, refunds, webhook security, and local operational fit.
- Approve privacy, content rules, moderation workflow, owner verification expectations, reporting process, and retention schedule.
- Decide upload limits, supported formats, and the video cap; estimate storage and bandwidth costs.
- Write acceptance criteria for visitor, owner, moderator, subscription, and expiry flows; build against a test environment with simulated payments first.
- Complete security, privacy, accessibility, and operational testing; review legal and consumer-disclosure obligations relevant to South Africa.
- Launch only after real payment verification, support ownership, policies, backups, monitoring, and incident handling are in place. Until then, keep all examples and interfaces clearly marked as a fictional preview.

## Handoff boundary

The agreed product requirements above are decisions to preserve. Items explicitly marked unresolved require Trio’s approval; do not silently invent policy or imply that a provider, backend, moderation system, or live service already exists. Preserve this separation between the fictional preview and any future production implementation.
