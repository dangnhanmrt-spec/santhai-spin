CREATE OR REPLACE FUNCTION security_private.chatbot_set_entry_deadline(p_round_id uuid, p_closes_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.chatbot_rounds; actor_email text;
begin
 if auth.uid() is null or security_private.chatbot_role() is distinct from 'owner' then raise exception 'Chỉ chủ sở hữu được cài giờ kết thúc' using errcode='42501'; end if;
 if p_closes_at is not null and not isfinite(p_closes_at) then raise exception 'Ngày giờ không hợp lệ'; end if;
 select * into r from public.chatbot_rounds where id=p_round_id for update;
 if not found then raise exception 'Không tìm thấy đợt'; end if;
 if r.status='closed' then raise exception 'Đợt đã chốt, không thể sửa'; end if;
 select email into actor_email from auth.users where id=auth.uid();
 update public.chatbot_rounds set entry_closes_at=p_closes_at where id=r.id;
 perform id from public.chatbot_voucher_pools where round_id=r.id order by (backup_for is not null),id for update;
 update public.chatbot_voucher_pools set expires_at=p_closes_at + interval '3 minutes' where round_id=r.id;
 insert into security_private.chatbot_audit(actor,email,action,details) values(auth.uid(),actor_email,'entry_deadline',jsonb_build_object('round',r.name,'before',r.entry_closes_at,'after',p_closes_at));
 return jsonb_build_object('entry_closes_at',p_closes_at);
end; $function$
;

-- Repair only unfinished rounds. Closed-round history remains untouched.
update public.chatbot_voucher_pools p set expires_at=r.entry_closes_at + interval '3 minutes'
from public.chatbot_rounds r where r.id=p.round_id and r.status in ('draft','active') and r.entry_closes_at is not null;
comment on column public.chatbot_voucher_pools.expires_at is 'Round issuance cutoff only; not POS voucher validity and never a rollover restriction.';

