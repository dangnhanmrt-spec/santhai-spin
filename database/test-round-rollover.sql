begin;
select set_config('request.jwt.claims',jsonb_build_object('sub',(select id from auth.users where email='dangnhan.mrt@gmail.com'),'role','authenticated')::text,true);
create temp table before_codes on commit drop as select v.*,p.round_id,p.prize_code,(p.backup_for is not null) backup from public.chatbot_vouchers v join public.chatbot_voucher_pools p on p.id=v.pool_id;
do $test$
declare result jsonb; n int; dest uuid:='50254f2f-65ae-4616-a01f-4524b0ab795a'; src uuid:='01fa7f0d-d0c7-4a00-8e4a-f9748cf96d60'; pid uuid;
begin
select count(*) into n from before_codes where round_id=src and status='available';
result:=security_private.chatbot_admin('transfer',jsonb_build_object('from',src,'to',dest));
if (result->>'moved')::int<>n or n<>1597 then raise exception 'wrong moved % expected %',result,n;end if;
if exists(select 1 from before_codes b join public.chatbot_vouchers v on v.id=b.id join public.chatbot_voucher_pools p on p.id=v.pool_id where b.status<>'available' and to_jsonb(v)<> (to_jsonb(b)-'round_id'-'prize_code'-'backup')) then raise exception 'issued history changed';end if;
if exists(select 1 from before_codes b join public.chatbot_vouchers v on v.id=b.id join public.chatbot_voucher_pools p on p.id=v.pool_id where b.prize_code<>p.prize_code or b.backup<>(p.backup_for is not null)) then raise exception 'mapping changed';end if;
result:=security_private.chatbot_admin('transfer',jsonb_build_object('from',src,'to',dest));
if (result->>'moved')::int<>0 then raise exception 'repeat moved codes';end if;
perform security_private.chatbot_admin('activate',jsonb_build_object('round_id',dest));
select id into pid from public.chatbot_voucher_pools where round_id=dest and prize_code='TP10k' and backup_for is null;
perform security_private.chatbot_set_entry_deadline(dest,now()-interval '1 minute');
if exists(select 1 from public.chatbot_voucher_pools where round_id=dest and expires_at<>now()+interval '2 minutes') then raise exception 'grace not synced';end if;
if public.chatbot_check_stock(array(select id from public.chatbot_voucher_pools where round_id=dest and backup_for is null))->>'stock_gate'<>'CLOSED' then raise exception 'entry still open';end if;
result:=public.chatbot_issue_code(pid,'123456789','ROLLOVER_TEST_GRACE');
if result->>'status'<>'success' then raise exception 'grace issue failed %',result;end if;
perform security_private.chatbot_set_entry_deadline(dest,now()-interval '4 minutes');
result:=public.chatbot_issue_code(pid,'123456789','ROLLOVER_TEST_EXPIRED');
if result->>'status'<>'expired' then raise exception 'post grace issue allowed %',result;end if;
end $test$;
rollback;
select 'PASS: 1597 transferred; repeat 0; mappings and issued history preserved; grace and gate enforced; all test changes rolled back' result;
