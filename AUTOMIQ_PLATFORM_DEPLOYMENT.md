# AUTOMIQ platform deployment checklist

## 1. Apply database migration
In Supabase Dashboard > SQL Editor, open and run:
`supabase/migrations/20261227000100_automiq_saas_core.sql`

This creates the service catalog, plans, customer accounts, subscriptions, credit ledger, jobs, row-level security, and transactional job submission/refund RPCs.

## 2. Configure Edge Function secrets
Supabase Dashboard > Edge Functions > Secrets. Add:
- `GEMINI_API_KEY`: Google AI Studio key.
- `SUPABASE_SERVICE_ROLE_KEY`: Project service_role key (keep secret; never put in GitHub or browser).
- `ALLOWED_ORIGIN`: `https://moatttta123-hash.github.io`

Supabase normally provides `SUPABASE_URL` and `SUPABASE_ANON_KEY` to Edge Functions. If the runtime does not, configure the project URL and anon key as function secrets. Never send any secret to ChatGPT or commit it.

## 3. Deploy Edge Function
Deploy `supabase/functions/execute-service-job/index.ts` as function name `execute-service-job` using Supabase CLI or the Dashboard editor. The function validates the customer's access token, only executes that customer's job, uses Gemini server-side, and refunds credits on execution failure.

## 4. Current supported automatic engines
The first engine version returns structured text deliverables for:
- social_post
- logo_brief (creative brief, not a rendered logo image)
- article
- product_copy
- landing_page (copy and page structure, not a deployed website)
- business_report

Image rendering, video, production website deployment, OAuth integrations, and live workflow execution are not yet implemented. Add providers and isolated workers before selling these as automated deliverables.

## 5. Billing is not active yet
The migration seeds draft plan definitions only. Do not collect money or advertise active recurring billing yet. A payment provider checkout and a verified server-side webhook must be implemented. Only that webhook may activate subscriptions and grant monthly credits. Never grant credits based on a browser success redirect.

## 6. Customer job submission
After login, the frontend calls authenticated RPC `submit_service_job` with:
- `p_service_id`
- `p_input`
- `p_idempotency_key` (unique random value, at least 12 chars)

The RPC atomically checks balance, deducts credits and creates a queued job. Then invoke `execute-service-job` with `{ "jobId": "<returned job_id>" }`. Display the returned result and refresh credit balance.

## 7. Before public launch
Test with two separate customer accounts: each must see only its own profile, credits, ledger and jobs. Test insufficient credits, repeated idempotency key, provider failure/refund, invalid token, and cross-user job IDs. Review SQL policies and Edge Function logs. Configure billing webhooks and terms/privacy/refund policies.
