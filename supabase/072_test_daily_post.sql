-- 072: send today's deals post once now (checks the Telegram setup). The daily job keeps running at 17:00 Cairo.
select private.call_notify_long('{"type":"daily_channel_post"}'::jsonb);
