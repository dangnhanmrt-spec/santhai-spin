begin;
select set_config('request.jwt.claims',jsonb_build_object('sub',(select id from auth.users where lower(email)='dangnhan.mrt@gmail.com'),'role','authenticated')::text,true);
select set_config('test.round',(select id::text from public.chatbot_rounds where campaign='BOTCAKE_LIVE'),true);
set local role authenticated;
do $$
declare r uuid:=current_setting('test.round')::uuid; ids uuid[]; g jsonb;
begin
 select array_agg(id) into ids from public.chatbot_voucher_pools where round_id=r and backup_for is null;
 perform public.chatbot_set_entry_deadline(r,now()+interval '1 day');
 g:=public.chatbot_check_stock(ids);
 if g->>'stock_gate'<>'OPEN' then raise exception 'future must open: %',g;end if;
 perform public.chatbot_set_entry_deadline(r,now());
 g:=public.chatbot_check_stock(ids);
 if g->>'stock_gate'<>'CLOSED' or g->>'close_reason'<>'time_ended' then raise exception 'boundary must close';end if;
 if public.chatbot_stock_overview(r)->'gate'<>g then raise exception 'overview inconsistent';end if;
 perform public.chatbot_set_entry_deadline(r,now()-interval '1 day');
 if public.chatbot_check_stock(ids)->>'stock_gate'<>'CLOSED' then raise exception 'past must close';end if;
end $$;
reset role;
do $$ declare p uuid; g jsonb; begin
 select id into p from public.chatbot_voucher_pools where round_id=current_setting('test.round')::uuid and backup_for is null and prize_code='TP10k';
 g:=public.chatbot_issue_code(p,'deadline-test-customer','deadline-test-event');
 if g->>'status'<>'issued' and g->>'status'<>'success' then raise exception 'existing turn cannot issue: %',g;end if;
end $$;
set local role authenticated;
select public.chatbot_set_entry_deadline(current_setting('test.round')::uuid,null);
do $$ begin if public.chatbot_stock_overview(current_setting('test.round')::uuid)->'gate'->>'stock_gate'<>'OPEN' then raise exception 'clear must reopen';end if;end $$;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000099"}',true);
do $$ begin
 begin perform public.chatbot_set_entry_deadline(current_setting('test.round')::uuid,now());raise exception 'unauthorized allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select 'PASS: before/equal/after deadline, overview, issuance, clear, unauthorized; all changes rolled back' as result;
rollback;
