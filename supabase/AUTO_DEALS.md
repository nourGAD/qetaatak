# Auto Deals: free, opt-in feeds

The six-hour cron uses the existing vault URL/notification secret and does not call Serper or SerpApi. Manual search remains available under its existing limits, and the legacy weekly refresh is unchanged until authorized feeds are available. The new cron adds no paid searches. A source is enabled only after the owner has permission to syndicate its offers, prices, photos and links.

Configure the **server-only** Edge Function setting `DEALS_PUBLIC_FEEDS` with a JSON array (up to four sources), e.g. a merchant's approved JSON feed endpoint, a short unique id, display name and the merchant domains. Do not put the configuration or any credentials in Git. Example schema (not a real URL):

```json
[{"id":"merchant","source":"Merchant","url":"https://example.com/approved-offers.json","merchantDomains":["example.com"]}]
```

Each public feed is an array of objects containing `title`, `product_url`, numeric `price`, numeric `original_price`, ISO-4217 `currency`, and ISO8601 `expires_at`. Optional `image_url` and `in_stock`. All prices must come from the merchant; no invented discounts or expiry dates. HTTPS product links must match the configured merchant domains; the engine verifies them using HEAD with redirects disabled. A link that cannot be verified is not imported. Maximum 20 offers per source per run, 512 KiB response limit, and a 24-hour verification TTL. A failed feed leaves its previous offers visible until the shorter of their expiry and TTL. Each feed is a snapshot; an absent offer is hidden on a successful refresh.

Affiliate linking uses the existing server-side AFFILIATE_RULES/AMAZON_TAG configuration and only approved program terms. No network-specific affiliate feeds are assumed to exist or have permission until the owner is approved. No paid API calls are made by the schedule. Admin can disable a source immediately and see aggregate accepted/rejected counts and last refresh. No source is configured by default.

## Network coupons (Admitad)

The same six-hour run also fills the **Coupons** tab from Admitad when these Edge Function secrets exist:
`ADMITAD_CLIENT_ID`, `ADMITAD_CLIENT_SECRET`, `ADMITAD_WEBSITE_ID` (the ad space id). Joining Admitad is free and
the network pays a commission on sales from its links. Coupons keep the countries they work in, so each visitor sees
their own country's coupons. A coupon that disappears from Admitad or expires is hidden automatically; coupons the
admin adds by hand are never touched.
