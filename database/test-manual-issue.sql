begin;
select set_config('request.jwt.claims',jsonb_build_object('sub',(select id from auth.users where email='dangnhan.mrt@gmail.com'),'role','authenticated')::text,true);
do $t$
declare rid uuid; ids jsonb; body jsonb; a jsonb; b jsonb; rejected boolean:=false;
begin
select id into rid from public.chatbot_rounds where status='active';
select jsonb_agg(id order by id) into ids from (select v.id from public.chatbot_vouchers v join public.chatbot_voucher_pools p on p.id=v.pool_id where p.round_id=rid and v.status='available' order by v.id limit 2) x;
body:=jsonb_build_object('round_id',rid,'ids',ids,'request_id','TEST-MANUAL-ROLLBACK','recipient','Kiểm thử');
a:=security_private.chatbot_admin('manual_issue',body);
if (a->>'count')::int<>2 then raise exception 'wrong count';end if;
b:=security_private.chatbot_admin('manual_issue',body);
if a<>b then raise exception 'retry differs';end if;
if (select count(*) from public.chatbot_vouchers where id in(select value::uuid from jsonb_array_elements_text(ids)) and status='issued' and issued_at is not null and customer_id='Thủ công · Kiểm thử')<>2 then raise exception 'wrong state';end if;
if (select count(*) from security_private.chatbot_audit where action='manual_issue' and details->>'request_id'='TEST-MANUAL-ROLLBACK')<>1 then raise exception 'duplicate audit';end if;
begin perform security_private.chatbot_admin('manual_issue',body||'{"request_id":"TEST-MANUAL-CONFLICT"}');exception when others then rejected:=true;end;
if not rejected then raise exception 'already issued accepted';end if;
perform set_config('request.jwt.claims','{}',true);rejected:=false;
begin perform security_private.chatbot_admin('manual_issue',body);exception when insufficient_privilege then rejected:=true;end;
if not rejected then raise exception 'anonymous accepted';end if;
end $t$;
rollback;
select 'PASS: bulk issue, issued state, retry same result, one audit, conflict rejected, anonymous rejected; no real codes consumed' result;
