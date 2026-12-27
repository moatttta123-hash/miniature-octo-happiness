# AUTOMIQ order engine setup

The Supabase project already has the initial tables `service_catalog`, `service_orders`, `credit_transactions`, `automation_jobs`, and related tables. The order engine below is written for those table names and columns.

## 1. Apply the follow-up SQL

Open Supabase Dashboard → SQL Editor. Copy and run:

`supabase/migrations/20261227000200_automiq_order_engine.sql`

This adds a per-customer points account, an idempotency key on orders, and the RPC functions that atomically debit points, create the order and queue entry, and refund failed orders. It does not grant any points or activate billing.

Do not run `20261227000100_automiq_saas_core.sql` against this database: that older migration uses a different schema (`service_jobs` and `credit_ledger`) from the tables already created here.

## 2. Deploy the Edge Function

Deploy `supabase/functions/execute-service-order/index.ts` using Supabase CLI or the Supabase Dashboard Edge Function editor, under the function name `execute-service-order`. Keep JWT verification enabled.

Add these Edge Function secrets in Supabase:
- `GEMINI_API_KEY`: the provider key from Google AI Studio.
- `SUPABASE_SERVICE_ROLE_KEY`: the project's service role key.
- `ALLOWED_ORIGIN`: `https://moatttta123-hash.github.io`

Never paste provider or service role keys into GitHub, the website, or this chat. Supabase supplies `SUPABASE_URL` and `SUPABASE_ANON_KEY` to functions by default.

## 3. Publish the customer workspace

After merging this branch into the GitHub Pages branch, open `workspace.html` from the published site. Customers can create an account, view active services and their points, submit a request, and see the generated result.

For automatic execution, both the follow-up SQL and the Edge Function must be deployed. A request is charged and queued in one database transaction, then the workspace invokes the worker. Failed provider calls mark the order failed and request a one-time points refund.

## 4. Points and billing

New customers start with zero points. Billing and recurring subscriptions are not implemented. An administrator may grant test points with the authenticated RPC `admin_adjust_customer_points`. Only a verified payment webhook should grant paid subscription points after billing is implemented; a browser redirect must never grant points.

## 5. Current service scope

The initial text engine supports the seeded `content`, `design_brief`, and `website_plan` services, plus `social_post`, `article`, `product_copy`, `landing_page`, and `business_report` if those service keys are added to the catalog. The design service returns a creative brief rather than a rendered image; the website service returns a plan and copy rather than a deployed site.

Image rendering, video, production website publishing, OAuth integrations, and live workflow execution are not implemented. External actions such as publishing, sending customer messages, purchases, or modifying live systems still need explicit customer approval and scoped credentials.

## 6. Launch checks

Before accepting paying customers, verify customer isolation with two accounts, insufficient points, repeated idempotency keys, provider failures and refunds, invalid tokens, and attempts to run another customer's order. Configure a payment provider, signed webhooks, terms, privacy and refund policies before enabling paid plans.
