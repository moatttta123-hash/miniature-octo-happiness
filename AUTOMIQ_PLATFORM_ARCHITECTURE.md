# AUTOMIQ Self-Service AI Platform — Architecture v1

## Product goal
A self-service SaaS: customer signs up, selects a subscription, receives monthly credits, submits a service request, and receives an automatically generated deliverable in their workspace.

## Existing foundation
- Public marketing site hosted on GitHub Pages.
- Supabase project with Auth and existing leads/admin_users.
- Existing admin dashboard and draft-reply Edge Function.
- The customer-facing SaaS is a separate authenticated workspace; never expose service-role keys in browser code.

## Architecture
1. GitHub Pages frontend: marketing, signup/login, customer workspace, service catalog, job status and result viewer.
2. Supabase Auth: customer identity.
3. Postgres: plans, subscriptions, customer profiles, credit accounts, immutable credit ledger, service catalog and jobs.
4. Postgres RPC: submit_service_job atomically validates identity, checks/locks balance, debits credits, writes ledger and queues a job. Idempotency key prevents duplicate charges.
5. Edge Functions: authenticated job submission and worker execution. Worker reads queued jobs, calls the selected provider using server-side secrets, stores output and updates status.
6. Storage: generated files in private per-user paths with short-lived signed URLs.
7. Billing provider: subscription checkout + verified webhooks. Webhook alone grants monthly credits; browser redirects never grant credits.
8. Observability: job attempts, provider errors, cost estimates, usage limits and refunds.

## First release service engines
- Text engine: article, product description, landing-page copy, business report and social content.
- Image engine: connect an image-generation provider and store image output in private Storage.
- Website engine: generate a static site bundle and provide a preview; deployment/publishing requires explicit customer confirmation.
- Workflow engine: create a proposed workflow specification first; connecting live customer accounts requires scoped OAuth credentials and explicit authorization.

## Credit and billing invariants
- All credit mutations are server-side.
- Every debit/grant/refund is an immutable ledger row.
- Job debit and queue insertion occur in one database transaction.
- Idempotency keys make retries safe.
- Failed jobs are refunded exactly once.
- Monthly credits are granted only by verified billing webhooks.
- Do not promise rollover until product policy is decided.
- Show credit cost before customer submission.

## Automatic execution and safety
Generation and internal processing are automatic. External side effects (publishing, sending messages, spending ad budget, deleting or modifying live customer data, purchases) remain disabled until the customer explicitly authorizes the exact action and connected account.

## Initial implementation boundary
The migration establishes the database and atomic credit/job submission. It does not by itself deploy to Supabase, configure billing, add provider secrets, publish Edge Functions, or complete visual frontend flows. Those require separate deployment/configuration steps and provider credentials stored only in Supabase Secrets.
