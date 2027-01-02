-- One test notification to the newest iPhone (the official account's phone), after the production APNs key was added.
select private.auto_message(t.user_id, 'test_push', 'تجربة إشعار الآيفون ✅ لو وصلك يبقى الإشعارات اشتغلت')
  from (select user_id from public.device_tokens where platform = 'ios' order by updated_at desc limit 1) t;
select 'sent' as result;
