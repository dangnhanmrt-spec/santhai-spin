begin;

-- A successful split import is replayable, so a lost response cannot import twice.
create table security_private.chatbot_import_batches (
 id uuid primary key, actor uuid not null, payload_hash text not null,
 result jsonb not null, created_at timestamptz not null default now()
);
alter table security_private.chatbot_import_batches enable row level security;

create function security_private.chatbot_split_import(
 p_main_pool_id uuid, p_codes text[], p_main_count integer default null,
 p_fingerprint text default null, p_request_id uuid default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare main public.chatbot_voucher_pools; backup public.chatbot_voucher_pools;
 r public.chatbot_rounds; normalized text[]; eligible text[]; total integer; unique_n integer;
 fingerprint text; payload_hash text; saved security_private.chatbot_import_batches; result jsonb;
begin
 if coalesce(security_private.chatbot_role(),'') not in ('owner','manager') then
  raise exception 'Cần quyền quản lý kho' using errcode='42501'; end if;
 total:=coalesce(cardinality(p_codes),0);
 if total<1 or total>10000 or exists(select 1 from unnest(p_codes) c where c is null or upper(btrim(c)) !~ '^[A-Z0-9_-]{5,64}$') then
  raise exception 'Nhập 1–10.000 mã hợp lệ, mỗi mã 5–64 ký tự'; end if;
 select array_agg(c order by first_at) into normalized from
  (select upper(btrim(code)) c,min(ord) first_at from unnest(p_codes) with ordinality t(code,ord) group by upper(btrim(code))) q;
 unique_n:=cardinality(normalized);
 payload_hash:=md5(jsonb_build_object('pool',p_main_pool_id,'codes',normalized,'main',p_main_count,'fingerprint',p_fingerprint)::text);
 if p_request_id is not null then
  perform pg_advisory_xact_lock(hashtextextended(p_request_id::text,0));
  select * into saved from security_private.chatbot_import_batches where id=p_request_id;
  if found then
   if saved.actor<>auth.uid() or saved.payload_hash<>payload_hash then raise exception 'Yêu cầu nhập mã không khớp'; end if;
   return saved.result||jsonb_build_object('replayed',true);
  end if;
 end if;
 select * into main from public.chatbot_voucher_pools where id=p_main_pool_id;
 if main.id is null or main.backup_for is not null then raise exception 'Kho chính không hợp lệ'; end if;
 -- Same order as close/transfer, then main before backup as in allocation and clear.
 select * into r from public.chatbot_rounds where id=main.round_id for share;
 if r.id is null or r.status='closed' then raise exception 'Đợt đã kết thúc, không thể nhập mã'; end if;
 perform id from public.chatbot_voucher_pools where id=main.id or backup_for=main.id order by (backup_for is not null),id for update;
 select * into backup from public.chatbot_voucher_pools where backup_for=main.id and round_id=r.id and prize_code=main.prize_code;
 if backup.id is null then raise exception 'Chưa có kho backup cùng giải'; end if;
 select coalesce(array_agg(c order by ord),'{}'::text[]) into eligible from unnest(normalized) with ordinality t(c,ord)
  where not exists(select 1 from public.chatbot_vouchers v where v.code=c);
 fingerprint:=md5(to_jsonb(eligible)::text);
 result:=jsonb_build_object('total',total,'duplicate_input',total-unique_n,'existing',unique_n-cardinality(eligible),
  'eligible',cardinality(eligible),'fingerprint',fingerprint,'main_pool_id',main.id,'backup_pool_id',backup.id);
 if p_request_id is null then return result; end if;
 if p_fingerprint is null or p_fingerprint<>fingerprint then raise exception 'Danh sách mã đã thay đổi. Hãy kiểm tra lại số lượng trước khi nhập'; end if;
 if p_main_count is null or p_main_count<0 or p_main_count>cardinality(eligible) or cardinality(eligible)=0 then raise exception 'Số mã phân bổ không hợp lệ'; end if;
 begin
  insert into public.chatbot_vouchers(pool_id,code)
   select case when ord<=p_main_count then main.id else backup.id end,c from unnest(eligible) with ordinality t(c,ord);
 exception when unique_violation then raise exception 'Một số mã vừa được nhập ở kho khác. Hãy kiểm tra lại; chưa có mã nào được nhập từ yêu cầu này'; end;
 result:=result||jsonb_build_object('inserted',cardinality(eligible),'main',p_main_count,'backup',cardinality(eligible)-p_main_count,
  'round_id',r.id,'prize_code',main.prize_code,'request_id',p_request_id);
 insert into security_private.chatbot_import_batches(id,actor,payload_hash,result) values(p_request_id,auth.uid(),payload_hash,result);
 insert into security_private.chatbot_audit(actor,email,action,details)
  select auth.uid(),email,'import_split',result from auth.users where id=auth.uid();
 return result;
end $$;
revoke all on function security_private.chatbot_split_import(uuid,text[],integer,text,uuid) from public,anon;
grant execute on function security_private.chatbot_split_import(uuid,text[],integer,text,uuid) to authenticated;
create function public.chatbot_split_import(p_main_pool_id uuid,p_codes text[],p_main_count integer default null,p_fingerprint text default null,p_request_id uuid default null)
 returns jsonb language sql security invoker set search_path='' as $$ select security_private.chatbot_split_import(p_main_pool_id,p_codes,p_main_count,p_fingerprint,p_request_id) $$;
revoke all on function public.chatbot_split_import(uuid,text[],integer,text,uuid) from public,anon;
grant execute on function public.chatbot_split_import(uuid,text[],integer,text,uuid) to authenticated;

create index chatbot_archive_pool on security_private.chatbot_cleared_vouchers ((record->>'pool_id'));

create function security_private.chatbot_history(p_round_id uuid,p_filters jsonb default '{}'::jsonb)
 returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; role_name text:=security_private.chatbot_role();
 mode text:=coalesce(p_filters->>'mode','rows'); grp text:=coalesce(p_filters->>'group','unissued');
 storage text:=coalesce(p_filters->>'storage','all'); v_source text:=coalesce(p_filters->>'source','all');
 prize text:=nullif(p_filters->>'prize',''); batch uuid:=nullif(p_filters->>'batch','')::uuid;
 term text:=upper(btrim(coalesce(p_filters->>'query',''))); off integer:=greatest(0,coalesce((p_filters->>'offset')::integer,0));
 lim integer:=least(1000,greatest(1,coalesce((p_filters->>'limit')::integer,100)));
begin
 if role_name is null then raise exception 'Tài khoản chưa được cấp quyền' using errcode='42501'; end if;
 if mode not in ('rows','batches','export') or grp not in ('issued','unissued','all') or storage not in ('all','main','backup') or v_source not in ('all','current','cleared') then raise exception 'Bộ lọc không hợp lệ'; end if;
 if mode='export' and role_name not in ('owner','manager') then raise exception 'Cần quyền quản lý kho để sao chép mã' using errcode='42501'; end if;
 if not exists(select 1 from public.chatbot_rounds where id=p_round_id) then raise exception 'Đợt không tồn tại'; end if;
 if mode='batches' then
  select coalesce(jsonb_agg(to_jsonb(x) order by x.at desc,x.id),'[]') into result from (
   select b.id,b.completed_at at,u.email,count(*) quantity,
    jsonb_agg(distinct jsonb_build_object('prize',p.prize_code,'backup',p.backup_for is not null)) pools
   from security_private.chatbot_clear_batches b
   join security_private.chatbot_cleared_vouchers c on c.batch_id=b.id
   join public.chatbot_voucher_pools p on p.id::text=c.record->>'pool_id'
   left join auth.users u on u.id=b.actor
   where p.round_id=p_round_id and b.completed_at is not null and (prize is null or p.prize_code=prize)
   group by b.id,u.email
  ) x;
  return result;
 end if;
 with records as (
  select 'v:'||v.id as row_id,v.code,v.status,v.customer_id,v.issued_at,v.created_at as at,p.prize_code,
   p.backup_for is not null as backup,'current'::text as source,null::uuid batch_id,null::text cleared_by,
   null::text reused_status,(v.issued_at is not null or v.status in ('issued','redeemed')) as was_issued
  from public.chatbot_vouchers v join public.chatbot_voucher_pools p on p.id=v.pool_id where p.round_id=p_round_id
  union all
  select 'c:'||c.voucher_id,c.record->>'code','cleared',c.record->>'customer_id',nullif(c.record->>'issued_at','')::timestamptz,b.completed_at,
   p.prize_code,p.backup_for is not null,'cleared',b.id,u.email,
   (select v.status from public.chatbot_vouchers v where v.code=c.record->>'code'),false
  from security_private.chatbot_cleared_vouchers c join security_private.chatbot_clear_batches b on b.id=c.batch_id
  join public.chatbot_voucher_pools p on p.id::text=c.record->>'pool_id' left join auth.users u on u.id=b.actor
  where p.round_id=p_round_id and b.completed_at is not null
 ), filtered as (
  select * from records x where (grp='all' or (grp='issued')=x.was_issued)
   and (prize is null or x.prize_code=prize) and (storage='all' or x.backup=(storage='backup'))
   and (v_source='all' or x.source=v_source) and (batch is null or x.batch_id=batch)
   and (term='' or strpos(upper(x.code),term)>0)
   and (not (p_filters ? 'exclude_ids') or x.row_id not in (select jsonb_array_elements_text(p_filters->'exclude_ids')))
   and (not (p_filters ? 'row_ids') or x.row_id in (select jsonb_array_elements_text(p_filters->'row_ids')))
 ), page as (select * from filtered order by at desc,row_id limit lim offset off)
 select jsonb_build_object('total',(select count(*) from filtered),'rows',coalesce((select jsonb_agg(to_jsonb(x) order by at desc,row_id) from page x),'[]')) into result;
 if mode='export' then
  insert into security_private.chatbot_audit(actor,email,action,details)
   select auth.uid(),email,'history_export',jsonb_build_object('round_id',p_round_id,'filters',p_filters,'count',jsonb_array_length(result->'rows')) from auth.users where id=auth.uid();
 end if;
 return result;
end $$;
revoke all on function security_private.chatbot_history(uuid,jsonb) from public,anon;
grant execute on function security_private.chatbot_history(uuid,jsonb) to authenticated;
create function public.chatbot_history(p_round_id uuid,p_filters jsonb default '{}'::jsonb)
 returns jsonb language sql security invoker set search_path='' as $$ select security_private.chatbot_history(p_round_id,p_filters) $$;
revoke all on function public.chatbot_history(uuid,jsonb) from public,anon;
grant execute on function public.chatbot_history(uuid,jsonb) to authenticated;
commit;
