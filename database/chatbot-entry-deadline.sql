begin;
alter table public.chatbot_rounds add column entry_closes_at timestamptz;
create function security_private.chatbot_set_entry_deadline(p_round_id uuid,p_closes_at timestamptz) returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.chatbot_rounds; actor_email text;
begin
 if auth.uid() is null or security_private.chatbot_role() is distinct from 'owner' then raise exception 'Chỉ chủ sở hữu được cài giờ kết thúc' using errcode='42501'; end if;
 if p_closes_at is not null and not isfinite(p_closes_at) then raise exception 'Ngày giờ không hợp lệ'; end if;
 select * into r from public.chatbot_rounds where id=p_round_id for update;
 if not found then raise exception 'Không tìm thấy đợt'; end if;
 if r.status='closed' then raise exception 'Đợt đã chốt, không thể sửa'; end if;
 select email into actor_email from auth.users where id=auth.uid();
 update public.chatbot_rounds set entry_closes_at=p_closes_at where id=r.id;
 insert into security_private.chatbot_audit(actor,email,action,details) values(auth.uid(),actor_email,'entry_deadline',jsonb_build_object('round',r.name,'before',r.entry_closes_at,'after',p_closes_at));
 return jsonb_build_object('entry_closes_at',p_closes_at);
end; $$;
revoke all on function security_private.chatbot_set_entry_deadline(uuid,timestamptz) from public,anon;
grant execute on function security_private.chatbot_set_entry_deadline(uuid,timestamptz) to authenticated;
create function public.chatbot_set_entry_deadline(p_round_id uuid,p_closes_at timestamptz) returns jsonb language sql security invoker set search_path='' as $$ select security_private.chatbot_set_entry_deadline(p_round_id,p_closes_at); $$;
revoke all on function public.chatbot_set_entry_deadline(uuid,timestamptz) from public,anon;
grant execute on function public.chatbot_set_entry_deadline(uuid,timestamptz) to authenticated;
create or replace function public.chatbot_check_stock(p_pool_ids uuid[]) returns jsonb language sql stable security invoker set search_path='' as $$
 with stocks as (
 select p.id,p.prize_code,p.round_id,r.entry_closes_at,
 p.enabled and (p.expires_at is null or p.expires_at>now()) and r.status='active' as active,
 (select count(*) from public.chatbot_vouchers v where v.pool_id=p.id and v.status='available') as remaining
 from public.chatbot_voucher_pools p left join public.chatbot_rounds r on r.id=p.round_id where p.id=any(p_pool_ids) and p.backup_for is null
 ), summary as (select count(*) as pool_count,count(*) filter(where remaining=0) as empty_count,bool_and(coalesce(active,false)) as active,count(distinct round_id) as rounds,min(entry_closes_at) as deadline from stocks)
 select jsonb_build_object('status',case when pool_count<>5 or rounds<>1 or not coalesce(active,false) then 'unavailable' else 'success' end,
 'stock_gate',case when pool_count=5 and rounds=1 and active and empty_count<3 and (deadline is null or now()<deadline) then 'OPEN' else 'CLOSED' end,
 'close_reason',case when pool_count<>5 or rounds<>1 or not coalesce(active,false) then 'unavailable' when deadline<=now() then 'time_ended' when empty_count>=3 then 'stock_exhausted' else null end,
 'entry_closes_at',deadline,'empty_main_pools',empty_count,'main_pool_count',pool_count,'close_threshold',3,
 'pools',coalesce((select jsonb_agg(jsonb_build_object('prize_code',prize_code,'remaining',remaining)) from stocks),'[]'::jsonb)) from summary;
$$;
commit;
